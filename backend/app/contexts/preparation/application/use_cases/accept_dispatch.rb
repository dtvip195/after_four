module Preparation
  module Application
    module UseCases
      class AcceptDispatch
        Result = Data.define(:ticket, :replayed) do
          def replayed? = replayed
        end

        EVENT_TYPE = "preparation.dispatch_requested"
        AGGREGATE_TYPE = "PreparationDispatch"
        UUID_FORMAT = Domain::ValueObjects::DispatchId::UUID_FORMAT

        def initialize(
          order_snapshot_source:, dispatch_repository:, ticket_repository:, attempt_repository:,
          outbox:, audit_log:, unit_of_work:, id_generator:, clock:, failure_reference_source:
        )
          @order_snapshot_source = order_snapshot_source
          @dispatch_repository = dispatch_repository
          @ticket_repository = ticket_repository
          @attempt_repository = attempt_repository
          @outbox = outbox
          @audit_log = audit_log
          @unit_of_work = unit_of_work
          @id_generator = id_generator
          @clock = clock
          @failure_reference_source = failure_reference_source
        end

        def call(outbox_event_id:, system_invocation_id:, attempt_key: system_invocation_id)
          event_id = canonical_uuid!(outbox_event_id, "outbox_event_invalid")
          invocation_id = canonical_uuid!(system_invocation_id, "system_invocation_invalid")
          candidate = outbox.find(outbox_event_id: event_id)
          validate_event!(candidate)
          attempt = attempt_repository.start(
            dispatch_id: candidate.aggregate_id,
            outbox_event_id: event_id,
            attempt_key: attempt_key,
            system_invocation_id: invocation_id,
            now: clock.call
          )
          result = nil

          unit_of_work.call do |transaction|
            dispatch = dispatch_repository.lock(candidate.aggregate_id)
            event = outbox.lock(outbox_event_id: event_id)
            validate_event!(event)
            validate_payload!(event, dispatch)

            existing = ticket_repository.find_by_dispatch_id(dispatch.id.to_s)
            if existing
              validate_existing!(existing, dispatch)
              outbox.acknowledge(event: event, now: clock.call) if event.status == "pending"
              attempt_repository.succeed(attempt_id: attempt.id, now: clock.call)
              result = Result.new(ticket: existing, replayed: true)
              next
            end

            unless event.status == "pending" && dispatch.status == "pending"
              fail_intake!("dispatch_not_pending", :evidence_integrity)
            end

            snapshot = supported_snapshot!(order_snapshot_source.fetch(order_id: dispatch.order_id))
            validate_snapshot!(snapshot, dispatch)
            accepted_at = clock.call
            ticket = build_ticket(snapshot, dispatch, accepted_at)

            ticket_repository.add(ticket)
            dispatch.accept!(now: accepted_at)
            dispatch_repository.save(dispatch)
            audit_log.ticket_created(
              transaction: transaction,
              ticket: ticket,
              dispatch: dispatch,
              outbox_event: event,
              system_invocation_id: invocation_id,
              now: accepted_at
            )
            outbox.acknowledge(event: event, now: accepted_at)
            attempt_repository.succeed(attempt_id: attempt.id, now: accepted_at)
            result = Result.new(ticket: ticket, replayed: false)
          end
          result
        rescue Errors::DispatchIntakeFailure => error
          record_failure(attempt, error)
          raise
        rescue Application::Ports::DispatchRepository::NotFound
          failure = Errors::DispatchIntakeFailure.new(
            "dispatch_missing",
            classification: :permanent,
            failure_reference: failure_reference_source.call
          )
          record_failure(attempt, failure)
          raise failure
        rescue Application::Ports::DispatchAttemptRepository::IntegrityFailure
          raise
        rescue StandardError => error
          failure = Errors::DispatchIntakeFailure.new(
            "intake_dependency_unavailable",
            classification: :transient,
            failure_reference: failure_reference_source.call
          )
          record_failure(attempt, failure)
          raise failure, cause: error
        end

        private

        attr_reader :order_snapshot_source, :dispatch_repository, :ticket_repository,
          :attempt_repository, :outbox, :audit_log, :unit_of_work, :id_generator, :clock,
          :failure_reference_source

        def record_failure(attempt, failure)
          return unless attempt

          attempt_repository.fail(
            attempt_id: attempt.id,
            classification: failure.classification,
            error_code: failure.code,
            failure_reference: failure.failure_reference || failure_reference_source.call,
            now: clock.call
          )
        end

        def validate_event!(event)
          unless event.is_a?(Ports::DispatchOutboxConsumer::Event) &&
              event.event_type == EVENT_TYPE && event.aggregate_type == AGGREGATE_TYPE &&
              canonical_uuid(event.id) && canonical_uuid(event.aggregate_id) &&
              event.payload.instance_of?(Hash) && %w[pending published].include?(event.status) &&
              event.occurred_at.is_a?(Time)
            fail_intake!("outbox_event_inconsistent", :evidence_integrity)
          end
        end

        def validate_payload!(event, dispatch)
          expected = {
            "order_id" => dispatch.order_id,
            "payment_id" => dispatch.payment_id,
            "branch_id" => dispatch.branch_id
          }
          unless event.aggregate_id == dispatch.id.to_s && event.payload == expected
            fail_intake!("outbox_payload_inconsistent", :evidence_integrity)
          end
        end

        def supported_snapshot!(result)
          unless result.is_a?(Ports::OrderSnapshotSource::Result)
            fail_intake!("order_snapshot_inconsistent", :evidence_integrity)
          end
          return result.snapshot if result.found?
          fail_intake!("order_snapshot_missing", :evidence_integrity) if result.not_found?
          fail_intake!("order_snapshot_unsupported", :unsupported) if result.unsupported?
          fail_intake!("order_snapshot_inconsistent", :evidence_integrity) if result.inconsistent?
          fail_intake!(
            "order_snapshot_unavailable",
            :transient,
            failure_reference: result.failure_reference
          )
        end

        def validate_snapshot!(snapshot, dispatch)
          unless snapshot.is_a?(Ports::OrderSnapshotSource::Snapshot) &&
              snapshot.order_id == dispatch.order_id && snapshot.branch_id == dispatch.branch_id &&
              canonical_uuid(snapshot.organization_id) && !snapshot.items.empty?
            fail_intake!("order_snapshot_scope_inconsistent", :evidence_integrity)
          end
        end

        def validate_existing!(ticket, dispatch)
          unless ticket.dispatch_id == dispatch.id.to_s && ticket.order_id == dispatch.order_id &&
              ticket.branch_id == dispatch.branch_id && dispatch.status == "dispatched"
            fail_intake!("existing_ticket_inconsistent", :evidence_integrity)
          end
        end

        def build_ticket(snapshot, dispatch, accepted_at)
          Domain::Aggregates::PreparationTicket.queued(
            id: id_generator.call,
            dispatch_id: dispatch.id.to_s,
            order_id: snapshot.order_id,
            organization_id: snapshot.organization_id,
            branch_id: snapshot.branch_id,
            order_number: snapshot.order_number,
            source_snapshot_fingerprint: snapshot.source_snapshot_fingerprint,
            items: snapshot.items.map do |item|
              {
                id: id_generator.call,
                source_order_item_id: item.source_order_item_id,
                product_id: item.product_id,
                product_name: item.product_name,
                variant_id: item.variant_id,
                variant_name: item.variant_name,
                modifier_snapshot: item.modifier_snapshot,
                source_confirmed_at: item.source_confirmed_at,
                source_price_version_id: item.source_price_version_id,
                source_publication_decision_reference: item.source_publication_decision_reference,
                source_quote_evidence_fingerprint: item.source_quote_evidence_fingerprint,
                quantity: item.quantity,
                note: item.note,
                created_at: accepted_at
              }
            end,
            accepted_at: accepted_at
          )
        end

        def canonical_uuid!(value, code)
          canonical_uuid(value) || fail_intake!(code, :evidence_integrity)
        end

        def canonical_uuid(value)
          canonical = value.to_s.downcase
          canonical if canonical.match?(UUID_FORMAT)
        end

        def fail_intake!(code, classification, failure_reference: nil)
          raise Errors::DispatchIntakeFailure.new(
            code,
            classification: classification,
            failure_reference: failure_reference
          )
        end
      end
    end
  end
end
