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
          outbox:, audit_log:, unit_of_work:, id_generator:, clock:, failure_reference_source:,
          transition_boundary:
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
          @transition_boundary = transition_boundary
        end

        def call(outbox_event_id:, attempt_id:, lease_token:)
          event_id = canonical_uuid!(outbox_event_id, "outbox_event_invalid")
          normalized_attempt_id = canonical_uuid!(attempt_id, "attempt_invalid")
          normalized_lease_token = canonical_uuid!(lease_token, "lease_token_invalid")
          attempt = attempt_repository.active(
            attempt_id: normalized_attempt_id,
            lease_token: normalized_lease_token,
            now: clock.call
          )
          unless attempt.outbox_event_id == event_id &&
              attempt.system_invocation_id == event_id
            fail_intake!("attempt_identity_inconsistent", :evidence_integrity)
          end
          invocation_id = attempt.system_invocation_id
          candidate = outbox.find(outbox_event_id: event_id)
          validate_event!(candidate)
          unless attempt.dispatch_id == candidate.aggregate_id
            fail_intake!("attempt_identity_inconsistent", :evidence_integrity)
          end
          result = nil
          source_snapshot_fingerprint = nil

          unit_of_work.call do |transaction|
            transition_context = transition_boundary.open_intake(
              connection: transaction.connection,
              attempt: attempt,
              lease_token: normalized_lease_token,
              outbox_event_id: event_id
            )
            event = outbox.lock(outbox_event_id: event_id)
            validate_event!(event)
            dispatch = dispatch_repository.lock(candidate.aggregate_id)
            validate_payload!(event, dispatch)
            snapshot = supported_snapshot!(
              order_snapshot_source.fetch_for_acceptance(order_id: dispatch.order_id)
            )
            if snapshot.is_a?(Ports::OrderSnapshotSource::Snapshot)
              source_snapshot_fingerprint = snapshot.source_snapshot_fingerprint
            end
            validate_snapshot!(snapshot, dispatch)
            transition_boundary.bind_intake_snapshot(
              connection: transaction.connection,
              context_id: transition_context,
              source_snapshot_fingerprint: snapshot.source_snapshot_fingerprint
            )

            existing = ticket_repository.find_by_dispatch_id(dispatch.id.to_s)
            if existing
              validate_existing!(existing, dispatch, snapshot)
              outbox.acknowledge(event: event, now: clock.call) if event.status == "pending"
              attempt_repository.succeed(
                attempt_id: attempt.id,
                lease_token: normalized_lease_token
              )
              transition_boundary.complete_intake(
                connection: transaction.connection,
                context_id: transition_context,
                audit_receipt: nil
              )
              result = Result.new(ticket: existing, replayed: true)
              next
            end

            unless event.status == "pending" && dispatch.status == "pending"
              fail_intake!("dispatch_not_pending", :evidence_integrity)
            end

            accepted_at = clock.call
            ticket = build_ticket(snapshot, dispatch, accepted_at)

            ticket_repository.add(ticket)
            dispatch.accept!(now: accepted_at)
            dispatch_repository.save(dispatch)
            audit_receipt = audit_log.ticket_created(
              transaction: transaction,
              transition_context: transition_context,
              ticket: ticket,
              dispatch: dispatch,
              outbox_event: event,
              system_invocation_id: invocation_id,
              now: accepted_at
            )
            outbox.acknowledge(event: event, now: accepted_at)
            attempt_repository.succeed(
              attempt_id: attempt.id,
              lease_token: normalized_lease_token
            )
            transition_boundary.complete_intake(
              connection: transaction.connection,
              context_id: transition_context,
              audit_receipt: audit_receipt
            )
            result = Result.new(ticket: ticket, replayed: false)
          end
          result
        rescue Errors::DispatchIntakeFailure => error
          record_failure(
            attempt, normalized_lease_token, error,
            source_snapshot_fingerprint: source_snapshot_fingerprint
          )
          raise
        rescue Application::Ports::DispatchRepository::NotFound
          failure = Errors::DispatchIntakeFailure.new(
            "dispatch_missing",
            classification: :permanent,
            failure_reference: failure_reference_source.call
          )
          record_failure(attempt, normalized_lease_token, failure)
          raise failure
        rescue Application::Ports::DispatchAttemptRepository::IntegrityFailure
          raise
        rescue Application::Ports::TransitionBoundary::RuntimeSecurityControlFailure => error
          failure = Errors::DispatchIntakeFailure.new(
            "transaction_integrity_failure",
            classification: :transient,
            failure_reference: failure_reference_source.call
          )
          record_failure(attempt, normalized_lease_token, failure)
          raise failure, cause: error
        rescue StandardError => error
          failure = Errors::DispatchIntakeFailure.new(
            "intake_dependency_unavailable",
            classification: :transient,
            failure_reference: failure_reference_source.call
          )
          record_failure(attempt, normalized_lease_token, failure)
          raise failure, cause: error
        end

        private

        attr_reader :order_snapshot_source, :dispatch_repository, :ticket_repository,
          :attempt_repository, :outbox, :audit_log, :unit_of_work, :id_generator, :clock,
          :failure_reference_source, :transition_boundary

        def record_failure(attempt, lease_token, failure, source_snapshot_fingerprint: nil)
          return unless attempt

          attempt_repository.fail(
            attempt_id: attempt.id,
            lease_token: lease_token,
            classification: failure.classification,
            error_code: failure.code,
            failure_reference: failure.failure_reference || failure_reference_source.call,
            source_snapshot_fingerprint: source_snapshot_fingerprint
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
          if result.found?
            unless result.snapshot.is_a?(Ports::OrderSnapshotSource::Snapshot)
              fail_intake!("intake_dependency_unavailable", :transient)
            end
            return result.snapshot
          end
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
              canonical_uuid(snapshot.brand_id) && snapshot.order_created_at.is_a?(Time) &&
              !snapshot.items.empty?
            fail_intake!("order_snapshot_scope_inconsistent", :evidence_integrity)
          end
        end

        def validate_existing!(ticket, dispatch, snapshot)
          unless ticket.dispatch_id == dispatch.id.to_s && ticket.order_id == dispatch.order_id &&
              ticket.brand_id == snapshot.brand_id &&
              ticket.branch_id == dispatch.branch_id && dispatch.status == "dispatched" &&
              ticket.order_number == snapshot.order_number &&
              ticket.service_channel == snapshot.channel &&
              ticket.table_reference == snapshot.table_reference &&
              ticket.order_created_at == snapshot.order_created_at &&
              ticket.source_snapshot_fingerprint == snapshot.source_snapshot_fingerprint &&
              exact_items?(ticket.items, snapshot.items)
            fail_intake!("existing_ticket_inconsistent", :evidence_integrity)
          end
        end

        def exact_items?(ticket_items, snapshot_items)
          return false unless ticket_items.length == snapshot_items.length

          persisted = ticket_items.to_h { |item| [ item.source_order_item_id, item ] }
          return false unless persisted.length == snapshot_items.length

          snapshot_items.all? do |source|
            item = persisted[source.source_order_item_id]
            item && item.product_id == source.product_id &&
              item.product_name == source.product_name &&
              item.variant_id == source.variant_id &&
              item.variant_name == source.variant_name &&
              item.modifier_snapshot == source.modifier_snapshot &&
              item.source_confirmed_at == source.source_confirmed_at &&
              item.source_price_version_id == source.source_price_version_id &&
              item.source_publication_decision_reference ==
                source.source_publication_decision_reference &&
              item.source_quote_evidence_fingerprint == source.source_quote_evidence_fingerprint &&
              item.quantity == source.quantity && item.note == source.note
          end
        end

        def build_ticket(snapshot, dispatch, accepted_at)
          Domain::Aggregates::PreparationTicket.queued(
            id: id_generator.call,
            dispatch_id: dispatch.id.to_s,
            order_id: snapshot.order_id,
            brand_id: snapshot.brand_id,
            branch_id: snapshot.branch_id,
            order_number: snapshot.order_number,
            service_channel: snapshot.channel,
            table_reference: snapshot.table_reference,
            order_created_at: snapshot.order_created_at,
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
