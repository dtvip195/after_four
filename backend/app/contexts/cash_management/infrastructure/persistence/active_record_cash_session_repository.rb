require "digest"

module CashManagement
  module Infrastructure
    module Persistence
      class ActiveRecordCashSessionRepository
        include Application::Ports::CashSessionRepository

        ACTIVE_STATUSES = %w[open counting discrepancy_review handover_pending].freeze
        DEFAULT_FLOAT = 2_000_000

        def initialize(audit_log:)
          @audit_log = audit_log
        end

        def current(brand_id:, branch_id:)
          record = active_scope(brand_id:, branch_id:).includes(
            :cash_movement_records, :cash_discrepancy_records
          ).first
          record && snapshot(record)
        end

        def open(authorization:, operating_day:, opening_amount:, reason:, idempotency_key:, now:)
          transaction do
            replay = CashSessionRecord.find_by(
              branch_id: authorization.branch_id,
              open_idempotency_key: idempotency_key
            )
            return replay_open!(
              replay, authorization:, operating_day:, opening_amount:, reason:, idempotency_key:
            ) if replay
            ensure_no_active!(authorization)
            drawer = drawer_for!(authorization, now)
            previous = CashSessionRecord.where(cash_drawer_id: drawer.id).order(sequence: :desc).lock.first
            sequence = previous ? previous.sequence + 1 : 1
            expected = previous&.closing_counted_amount || DEFAULT_FLOAT
            variance = opening_amount - expected
            require_reason!(reason) unless variance.zero?
            record = CashSessionRecord.create!(
              id: SecureRandom.uuid,
              brand_id: authorization.brand_id,
              branch_id: authorization.branch_id,
              cash_drawer_id: drawer.id,
              previous_cash_session_id: previous&.id,
              operating_day: operating_day,
              sequence: sequence,
              status: "open",
              custodian_actor_id: authorization.actor_id,
              opening_expected_amount: expected,
              opening_counted_amount: opening_amount,
              opened_at: now,
              open_idempotency_key: idempotency_key,
              created_at: now,
              updated_at: now
            )
            count = append_count!(
              record:, type: "opening", expected:, actual: opening_amount,
              actor_id: authorization.actor_id, reason: reason, idempotency_key:, now:
            )
            append_discrepancy!(record:, count:, kind: "opening", variance:, reason:, now:) unless variance.zero?
            audit!(record:, authorization:, operation: "opened", idempotency_key:, now:)
            snapshot(record.reload)
          end
        rescue ActiveRecord::RecordNotUnique
          replay = CashSessionRecord.find_by(
            branch_id: authorization.branch_id,
            open_idempotency_key: idempotency_key
          )
          return replay_open!(
            replay, authorization:, operating_day:, opening_amount:, reason:, idempotency_key:
          ) if replay

          raise Domain::Errors::RuleViolation.new("cash_session_already_active", "A Cash Session is already active")
        end

        def count(authorization:, actual_amount:, reason:, idempotency_key:, now:)
          transaction do
            existing = CashCountRecord.find_by(
              branch_id: authorization.branch_id,
              count_type: "closing",
              idempotency_key: idempotency_key
            )
            return replay_count!(existing, authorization:, actual_amount:, reason:) if existing

            record = active_for_update!(authorization)
            aggregate = domain_session(record)
            aggregate.begin_count!(
              actor_id: authorization.actor_id,
              unresolved_discrepancy: open_discrepancy?(record),
              at: now
            )
            count_id = SecureRandom.uuid
            aggregate.record_count!(
              count_id:,
              actor_id: authorization.actor_id,
              actual_amount:,
              reason:,
              at: now
            )
            count = append_count!(
              id: count_id,
              record:,
              type: "closing",
              expected: aggregate.expected_amount,
              actual: aggregate.counted_amount,
              actor_id: aggregate.counted_by_actor_id,
              reason: aggregate.count_reason,
              idempotency_key:,
              now:
            )
            record.update!(
              status: aggregate.status,
              closing_expected_amount: aggregate.expected_amount,
              closing_counted_amount: aggregate.counted_amount,
              variance_amount: aggregate.variance_amount,
              count_reason: aggregate.count_reason,
              counted_at: aggregate.counted_at,
              updated_at: now
            )
            unless aggregate.variance_amount.zero?
              append_discrepancy!(
                record:, count:, kind: "closing", variance: aggregate.variance_amount,
                reason: aggregate.count_reason, now:
              )
            end
            audit!(record:, authorization:, operation: "counted", idempotency_key:, now:)
            snapshot(record.reload)
          end
        rescue ActiveRecord::RecordNotUnique
          existing = CashCountRecord.find_by(
            branch_id: authorization.branch_id,
            count_type: "closing",
            idempotency_key: idempotency_key
          )
          return replay_count!(existing, authorization:, actual_amount:, reason:) if existing

          raise
        end

        def close(authorization:, idempotency_key:, now:)
          transaction do
            replay = CashSessionRecord.find_by(
              branch_id: authorization.branch_id,
              close_idempotency_key: idempotency_key
            )
            return replay_close!(replay, authorization:, forced: false) if replay

            record = active_for_update!(authorization)
            aggregate = domain_session(record)
            aggregate.close!(
              actor_id: authorization.actor_id,
              authority_kind: authorization.authority_kind,
              unresolved_discrepancy: open_discrepancy?(record),
              at: now
            )
            record.update!(
              status: aggregate.status,
              closed_by_actor_id: aggregate.closed_by_actor_id,
              closed_at: aggregate.closed_at,
              close_idempotency_key: idempotency_key,
              updated_at: now
            )
            audit!(record:, authorization:, operation: "closed", idempotency_key:, now:)
            snapshot(record.reload)
          end
        rescue ActiveRecord::RecordNotUnique
          replay = CashSessionRecord.find_by(
            branch_id: authorization.branch_id,
            close_idempotency_key: idempotency_key
          )
          return replay_close!(replay, authorization:, forced: false) if replay

          raise
        end

        def force_close(authorization:, actual_amount:, reason:, idempotency_key:, now:)
          transaction do
            replay = CashSessionRecord.find_by(
              branch_id: authorization.branch_id,
              close_idempotency_key: idempotency_key
            )
            return replay_force_close!(
              replay, authorization:, actual_amount:, reason:
            ) if replay
            record = active_for_update!(authorization)
            aggregate = domain_session(record)
            aggregate.force_close!(
              actor_id: authorization.actor_id,
              authority_kind: authorization.authority_kind,
              actual_amount:,
              reason:,
              at: now
            )
            count = append_count!(
              record:,
              type: "forced_close",
              expected: aggregate.expected_amount,
              actual: aggregate.counted_amount,
              actor_id: aggregate.counted_by_actor_id,
              reason: aggregate.count_reason,
              idempotency_key:,
              now:
            )
            unless aggregate.variance_amount.zero?
              open_discrepancy = record.cash_discrepancy_records.lock.find_by(status: "open")
              if open_discrepancy
                open_discrepancy.update!(
                  cash_count_id: count.id,
                  kind: "forced_close",
                  variance_amount: aggregate.variance_amount,
                  reason: aggregate.count_reason,
                  updated_at: now
                )
              else
                append_discrepancy!(
                  record:, count:, kind: "forced_close", variance: aggregate.variance_amount,
                  reason: aggregate.count_reason, now:
                )
              end
            end
            record.update!(
              status: aggregate.status,
              closing_expected_amount: aggregate.expected_amount,
              closing_counted_amount: aggregate.counted_amount,
              variance_amount: aggregate.variance_amount,
              count_reason: aggregate.count_reason,
              counted_at: aggregate.counted_at,
              forced_close: aggregate.forced_close,
              forced_close_reason: aggregate.forced_close_reason,
              closed_by_actor_id: aggregate.closed_by_actor_id,
              closed_at: aggregate.closed_at,
              close_idempotency_key: idempotency_key,
              updated_at: now
            )
            audit!(record:, authorization:, operation: "force_closed", idempotency_key:, now:)
            snapshot(record.reload)
          end
        rescue ActiveRecord::RecordNotUnique
          replay = CashSessionRecord.find_by(
            branch_id: authorization.branch_id,
            close_idempotency_key: idempotency_key
          )
          return replay_force_close!(replay, authorization:, actual_amount:, reason:) if replay

          raise
        end

        def dispose(authorization:, classification:, reason:, idempotency_key:, now:)
          transaction do
            replay = CashDiscrepancyRecord.find_by(
              branch_id: authorization.branch_id,
              disposition_idempotency_key: idempotency_key
            )
            return replay_disposition!(replay, authorization:, classification:, reason:) if replay

            record = discrepancy_session_for_update!(authorization)
            aggregate = domain_session(record)
            aggregate.disposition!(
              actor_id: authorization.actor_id,
              authority_kind: authorization.authority_kind,
              classification:,
              reason:,
              at: now
            )
            discrepancy = record.cash_discrepancy_records.lock.find_by!(status: "open")
            discrepancy.update!(
              status: "disposed",
              disposition: aggregate.discrepancy_disposition,
              disposition_reason: aggregate.disposition_reason,
              disposed_by_actor_id: aggregate.disposition_actor_id,
              disposition_idempotency_key: idempotency_key,
              disposed_at: now,
              updated_at: now
            )
            if record.variance_amount && !record.variance_amount.zero?
              record.update!(
                discrepancy_disposition: aggregate.discrepancy_disposition,
                disposition_reason: aggregate.disposition_reason,
                disposition_actor_id: aggregate.disposition_actor_id,
                disposed_at: aggregate.disposed_at,
                updated_at: now
              )
            end
            audit!(record:, authorization:, operation: "discrepancy_disposed", idempotency_key:, now:)
            snapshot(record.reload)
          end
        rescue ActiveRecord::RecordNotUnique
          replay = CashDiscrepancyRecord.find_by(
            branch_id: authorization.branch_id,
            disposition_idempotency_key: idempotency_key
          )
          return replay_disposition!(replay, authorization:, classification:, reason:) if replay

          raise
        end

        def request_handover(
          authorization:, incoming_actor_id:, actual_amount:, reason:, idempotency_key:, now:
        )
          transaction do
            existing = CashHandoverRecord.find_by(
              branch_id: authorization.branch_id,
              request_idempotency_key: idempotency_key
            )
            return replay_handover_request!(
              existing, authorization:, incoming_actor_id:, actual_amount:, reason:
            ) if existing

            record = active_for_update!(authorization)
            aggregate = domain_session(record)
            aggregate.request_handover!(
              outgoing_actor_id: authorization.actor_id,
              incoming_actor_id:,
              actual_amount:,
              reason:,
              unresolved_discrepancy: open_discrepancy?(record),
              at: now
            )
            incoming = incoming_actor_id.to_s.downcase
            count = append_count!(
              record:,
              type: "handover",
              expected: aggregate.expected_amount,
              actual: aggregate.counted_amount,
              actor_id: aggregate.counted_by_actor_id,
              reason: aggregate.count_reason,
              idempotency_key:,
              now:
            )
            CashHandoverRecord.create!(
              id: SecureRandom.uuid,
              brand_id: authorization.brand_id,
              branch_id: authorization.branch_id,
              outgoing_cash_session_id: record.id,
              outgoing_actor_id: authorization.actor_id,
              incoming_actor_id: incoming,
              expected_amount: aggregate.expected_amount,
              actual_amount: aggregate.counted_amount,
              variance_amount: aggregate.variance_amount,
              reason: aggregate.count_reason,
              status: "pending",
              request_idempotency_key: idempotency_key,
              requested_at: now,
              created_at: now,
              updated_at: now
            )
            record.update!(
              status: aggregate.status,
              closing_expected_amount: aggregate.expected_amount,
              closing_counted_amount: aggregate.counted_amount,
              variance_amount: aggregate.variance_amount,
              count_reason: aggregate.count_reason,
              counted_at: aggregate.counted_at,
              updated_at: now
            )
            unless aggregate.variance_amount.zero?
              append_discrepancy!(
                record:, count:, kind: "handover", variance: aggregate.variance_amount,
                reason: aggregate.count_reason, now:
              )
            end
            audit!(record:, authorization:, operation: "handover_requested", idempotency_key:, now:)
            snapshot(record.reload)
          end
        rescue ActiveRecord::RecordNotUnique
          existing = CashHandoverRecord.find_by(
            branch_id: authorization.branch_id,
            request_idempotency_key: idempotency_key
          )
          return replay_handover_request!(
            existing, authorization:, incoming_actor_id:, actual_amount:, reason:
          ) if existing

          raise
        end

        def accept_handover(authorization:, handover_id:, idempotency_key:, now:)
          transaction do
            handover = CashHandoverRecord.lock.find_by!(
              id: handover_id,
              brand_id: authorization.brand_id,
              branch_id: authorization.branch_id
            )
            if handover.status == "accepted"
              if handover.acceptance_idempotency_key == idempotency_key &&
                  handover.incoming_actor_id.to_s == authorization.actor_id.to_s
                return snapshot(CashSessionRecord.find(handover.incoming_cash_session_id))
              end
              raise Domain::Errors::RuleViolation.new("idempotency_conflict", "Handover was already accepted")
            end
            outgoing = CashSessionRecord.lock.find(handover.outgoing_cash_session_id)
            aggregate = domain_session(outgoing)
            aggregate.accept_handover!(
              actor_id: authorization.actor_id,
              expected_incoming_actor_id: handover.incoming_actor_id,
              unresolved_discrepancy: open_discrepancy?(outgoing),
              at: now
            )
            outgoing.update!(
              status: aggregate.status,
              closed_by_actor_id: aggregate.closed_by_actor_id,
              closed_at: aggregate.closed_at,
              close_idempotency_key: internal_idempotency_key("handover-close", handover.id, idempotency_key),
              updated_at: now
            )
            successor = CashSessionRecord.create!(
              id: SecureRandom.uuid,
              brand_id: authorization.brand_id,
              branch_id: authorization.branch_id,
              cash_drawer_id: outgoing.cash_drawer_id,
              previous_cash_session_id: outgoing.id,
              operating_day: outgoing.operating_day,
              sequence: outgoing.sequence + 1,
              status: "open",
              custodian_actor_id: authorization.actor_id,
              opening_expected_amount: handover.actual_amount,
              opening_counted_amount: handover.actual_amount,
              opened_at: now,
              open_idempotency_key: internal_idempotency_key("handover-open", handover.id, idempotency_key),
              created_at: now,
              updated_at: now
            )
            append_count!(
              record: successor, type: "opening", expected: handover.actual_amount,
              actual: handover.actual_amount, actor_id: authorization.actor_id,
              reason: nil,
              idempotency_key: internal_idempotency_key("handover-count", handover.id, idempotency_key),
              now: now
            )
            handover.update!(
              status: "accepted",
              incoming_cash_session_id: successor.id,
              acceptance_idempotency_key: idempotency_key,
              accepted_at: now,
              updated_at: now
            )
            audit!(record: outgoing, authorization:, operation: "handover_accepted", idempotency_key:, now:)
            snapshot(successor.reload)
          end
        rescue ActiveRecord::RecordNotFound
          raise Domain::Errors::RuleViolation.new("resource_not_found", "Cash handover was not found")
        end

        def authorize_movement(
          authorization:, movement_type:, direction:, amount:, source_classification:, reason:,
          evidence_digest:, discrepancy_id:, idempotency_key:, now:
        )
          transaction do
            replay = CashMovementAuthorizationRecord.find_by(
              branch_id: authorization.branch_id,
              approval_idempotency_key: idempotency_key
            )
            return replay_movement_authorization!(
              replay,
              authorization:,
              movement_type:,
              direction:,
              amount:,
              source_classification:,
              reason:,
              evidence_digest:,
              discrepancy_id:
            ) if replay
            record = active_for_update!(authorization)
            linked_disposition = if discrepancy_id
              record.cash_discrepancy_records.find_by(
                id: discrepancy_id,
                status: "disposed"
              )&.disposition
            end
            domain_session(record).authorize_manual_movement!(
              movement_type:,
              direction:,
              linked_discrepancy_disposition: linked_disposition
            )
            movement = CashMovementAuthorizationRecord.create!(
              id: SecureRandom.uuid,
              brand_id: authorization.brand_id,
              branch_id: authorization.branch_id,
              cash_session_id: record.id,
              cash_discrepancy_id: discrepancy_id,
              movement_type: movement_type,
              direction: direction,
              amount: amount,
              source_classification: source_classification,
              reason: reason,
              approval_evidence_digest: evidence_digest,
              status: "approved",
              approved_by_actor_id: authorization.actor_id,
              approval_idempotency_key: idempotency_key,
              approved_at: now,
              created_at: now,
              updated_at: now
            )
            audit!(record:, authorization:, operation: "movement_authorized", idempotency_key:, now:)
            movement_authorization_snapshot(movement)
          end
        rescue ActiveRecord::InvalidForeignKey, ActiveRecord::RecordNotFound
          raise Domain::Errors::RuleViolation.new("cash_discrepancy_invalid", "Linked discrepancy is invalid")
        rescue ActiveRecord::RecordNotUnique
          replay = CashMovementAuthorizationRecord.find_by(
            branch_id: authorization.branch_id,
            approval_idempotency_key: idempotency_key
          )
          return replay_movement_authorization!(
            replay,
            authorization:,
            movement_type:,
            direction:,
            amount:,
            source_classification:,
            reason:,
            evidence_digest:,
            discrepancy_id:
          ) if replay

          raise
        end

        def execute_movement(authorization:, authorization_id:, evidence_digest:, idempotency_key:, now:)
          transaction do
            movement = CashMovementAuthorizationRecord.lock.find_by!(
              id: authorization_id,
              brand_id: authorization.brand_id,
              branch_id: authorization.branch_id
            )
            if movement.status == "executed"
              if movement.execution_idempotency_key == idempotency_key &&
                  movement.executed_by_actor_id.to_s == authorization.actor_id.to_s &&
                  movement.execution_evidence_digest == evidence_digest
                return movement_authorization_snapshot(movement)
              end
              raise Domain::Errors::RuleViolation.new("idempotency_conflict", "Movement was already executed")
            end
            record = active_for_update!(authorization)
            domain_session(record).validate_movement_execution!(
              authorized_cash_session_id: movement.cash_session_id,
              approver_actor_id: movement.approved_by_actor_id,
              executor_actor_id: authorization.actor_id
            )
            CashMovementRecord.create!(
              id: SecureRandom.uuid,
              brand_id: movement.brand_id,
              branch_id: movement.branch_id,
              cash_session_id: movement.cash_session_id,
              movement_type: movement.movement_type,
              direction: movement.direction,
              amount: movement.amount,
              currency_code: "VND",
              source_type: "cash_movement_authorization",
              source_id: movement.id,
              actor_id: authorization.actor_id,
              evidence_digest: evidence_digest,
              occurred_at: now,
              created_at: now
            )
            movement.update!(
              status: "executed",
              executed_by_actor_id: authorization.actor_id,
              execution_idempotency_key: idempotency_key,
              execution_evidence_digest: evidence_digest,
              executed_at: now,
              updated_at: now
            )
            audit!(record:, authorization:, operation: "movement_executed", idempotency_key:, now:)
            movement_authorization_snapshot(movement)
          end
        rescue ActiveRecord::RecordNotFound
          raise Domain::Errors::RuleViolation.new("resource_not_found", "Cash movement authorization was not found")
        end

        def append_source_movement(
          brand_id:, branch_id:, actor_id:, movement_type:, amount:, source_type:,
          source_id:, evidence_digest:, occurred_at:, authority_kind:
        )
          within_transaction do
            existing = CashMovementRecord.find_by(source_type: source_type, source_id: source_id)
            return replay_source_movement!(
              existing,
              brand_id:,
              branch_id:,
              actor_id:,
              movement_type:,
              amount:,
              source_type:,
              source_id:,
              evidence_digest:,
              occurred_at:
            ) if existing
            record = active_scope(brand_id:, branch_id:).lock.first
            unless record
              raise Domain::Errors::RuleViolation.new(
                "cash_session_required", "An open Cash Session is required for cash movement"
              )
            end
            movement = domain_session(record).append_source_movement!(
              movement_id: SecureRandom.uuid,
              movement_type:,
              amount:,
              actor_id:,
              authority_kind:,
              occurred_at:
            )
            CashMovementRecord.create!(
              id: movement.id,
              brand_id: brand_id,
              branch_id: branch_id,
              cash_session_id: record.id,
              movement_type: movement_type,
              direction: movement.direction,
              amount: amount,
              currency_code: "VND",
              source_type: source_type,
              source_id: source_id,
              actor_id: actor_id,
              evidence_digest: evidence_digest,
              occurred_at: occurred_at,
              created_at: occurred_at
            )
          end
        rescue ActiveRecord::RecordNotUnique
          existing = CashMovementRecord.find_by(source_type: source_type, source_id: source_id)
          return replay_source_movement!(
            existing,
            brand_id:,
            branch_id:,
            actor_id:,
            movement_type:,
            amount:,
            source_type:,
            source_id:,
            evidence_digest:,
            occurred_at:
          ) if existing

          raise
        end

        private

        attr_reader :audit_log

        def transaction(&)
          ActiveRecord::Base.transaction(isolation: :serializable, &)
        rescue ActiveRecord::SerializationFailure, ActiveRecord::Deadlocked
          raise Domain::Errors::RuleViolation.new("concurrent_modification", "Cash Session changed concurrently")
        end

        def within_transaction(&)
          if ActiveRecord::Base.connection.transaction_open?
            yield
          else
            transaction(&)
          end
        end

        def active_scope(brand_id:, branch_id:)
          CashSessionRecord.where(
            brand_id: brand_id,
            branch_id: branch_id,
            status: ACTIVE_STATUSES
          )
        end

        def active_for_update!(authorization)
          active_scope(
            brand_id: authorization.brand_id,
            branch_id: authorization.branch_id
          ).lock.first || raise(
            Domain::Errors::RuleViolation.new("cash_session_required", "An active Cash Session is required")
          )
        end

        def discrepancy_session_for_update!(authorization)
          CashSessionRecord.joins(:cash_discrepancy_records).where(
            brand_id: authorization.brand_id,
            branch_id: authorization.branch_id,
            cash_discrepancies: { status: "open" }
          ).lock.first || raise(
            Domain::Errors::RuleViolation.new("cash_discrepancy_required", "An open Cash discrepancy is required")
          )
        end

        def ensure_no_active!(authorization)
          return unless active_scope(
            brand_id: authorization.brand_id,
            branch_id: authorization.branch_id
          ).lock.exists?

          raise Domain::Errors::RuleViolation.new("cash_session_already_active", "A Cash Session is already active")
        end

        def drawer_for!(authorization, now)
          CashDrawerRecord.find_or_create_by!(branch_id: authorization.branch_id) do |drawer|
            drawer.id = SecureRandom.uuid
            drawer.brand_id = authorization.brand_id
            drawer.code = "SHARED"
            drawer.currency_code = "VND"
            drawer.status = "active"
            drawer.created_at = now
            drawer.updated_at = now
          end
        end

        def append_count!(record:, type:, expected:, actual:, actor_id:, reason:, idempotency_key:,
          now:, id: SecureRandom.uuid)
          CashCountRecord.create!(
            id:,
            brand_id: record.brand_id,
            branch_id: record.branch_id,
            cash_session_id: record.id,
            count_type: type,
            expected_amount: expected,
            actual_amount: actual,
            variance_amount: actual - expected,
            actor_id: actor_id,
            reason: normalized_reason(reason),
            idempotency_key: idempotency_key,
            counted_at: now,
            created_at: now
          )
        end

        def append_discrepancy!(record:, count:, kind:, variance:, reason:, now:)
          CashDiscrepancyRecord.create!(
            id: SecureRandom.uuid,
            brand_id: record.brand_id,
            branch_id: record.branch_id,
            cash_session_id: record.id,
            cash_count_id: count.id,
            kind: kind,
            variance_amount: variance,
            reason: normalized_reason(reason),
            status: "open",
            opened_at: now,
            created_at: now,
            updated_at: now
          )
        end

        def open_discrepancy?(record)
          record.cash_discrepancy_records.where(status: "open").exists?
        end

        def domain_session(record)
          count = record.cash_count_records.where.not(count_type: "opening")
            .order(:counted_at, :id).last
          movements = record.cash_movement_records.order(:occurred_at, :id).map do |movement|
            Domain::Entities::CashMovement.new(
              id: movement.id,
              movement_type: movement.movement_type,
              amount: movement.amount,
              direction: movement.direction,
              occurred_at: movement.occurred_at
            )
          end
          Domain::Aggregates::CashSession.new(
            id: record.id,
            brand_id: record.brand_id,
            branch_id: record.branch_id,
            drawer_id: record.cash_drawer_id,
            operating_day: record.operating_day,
            custodian_actor_id: record.custodian_actor_id,
            opening_amount: record.opening_counted_amount,
            opened_at: record.opened_at,
            status: record.status,
            movements:,
            count_id: count&.id,
            counted_by_actor_id: count&.actor_id,
            counted_amount: record.closing_counted_amount,
            variance_amount: record.variance_amount,
            count_reason: record.count_reason,
            discrepancy_disposition: record.discrepancy_disposition,
            disposition_reason: record.disposition_reason,
            disposition_actor_id: record.disposition_actor_id,
            counted_at: record.counted_at,
            disposed_at: record.disposed_at,
            forced_close: record.forced_close,
            forced_close_reason: record.forced_close_reason,
            closed_by_actor_id: record.closed_by_actor_id,
            closed_at: record.closed_at
          )
        end

        def snapshot(record)
          movements = record.cash_movement_records.to_a
          handover = CashHandoverRecord.find_by(outgoing_cash_session_id: record.id, status: "pending")
          Application::Contracts::SessionSnapshot.new(
            id: record.id.to_s,
            brand_id: record.brand_id.to_s,
            branch_id: record.branch_id.to_s,
            drawer_id: record.cash_drawer_id.to_s,
            operating_day: record.operating_day,
            sequence: record.sequence,
            status: record.status,
            custodian_actor_id: record.custodian_actor_id.to_s,
            opening_expected_amount: record.opening_expected_amount,
            opening_counted_amount: record.opening_counted_amount,
            expected_amount: record.opening_counted_amount + movements.sum { |item| item.amount * item.direction },
            closing_counted_amount: record.closing_counted_amount,
            variance_amount: record.variance_amount,
            count_reason: record.count_reason,
            discrepancy_disposition: record.discrepancy_disposition,
            forced_close: record.forced_close,
            forced_close_reason: record.forced_close_reason,
            opened_at: record.opened_at,
            counted_at: record.counted_at,
            closed_at: record.closed_at,
            movement_count: movements.length,
            pending_handover: handover && {
              id: handover.id.to_s,
              incoming_actor_id: handover.incoming_actor_id.to_s,
              actual_amount: handover.actual_amount,
              variance_amount: handover.variance_amount,
              requested_at: handover.requested_at
            }.freeze
          )
        end

        def audit!(record:, authorization:, operation:, idempotency_key:, now:)
          audit_log.append(
            branch_id: record.branch_id,
            actor_id: authorization.actor_id,
            operation: operation,
            session_id: record.id,
            command_key: idempotency_key,
            metadata: {
              brand_id: record.brand_id,
              capability: authorization.capability,
              authority_kind: authorization.authority_kind,
              correlation_id: authorization.correlation_id
            },
            occurred_at: now
          )
        end

        def movement_authorization_snapshot(record)
          {
            id: record.id.to_s,
            cash_session_id: record.cash_session_id.to_s,
            movement_type: record.movement_type,
            direction: record.direction,
            amount: record.amount,
            source_classification: record.source_classification,
            reason: record.reason,
            status: record.status,
            approved_by_actor_id: record.approved_by_actor_id.to_s,
            executed_by_actor_id: record.executed_by_actor_id&.to_s,
            approved_at: record.approved_at,
            executed_at: record.executed_at
          }.freeze
        end

        def replay_open!(record, authorization:, operating_day:, opening_amount:, reason:, idempotency_key:)
          opening_count = CashCountRecord.find_by(
            cash_session_id: record.id,
            count_type: "opening",
            idempotency_key: idempotency_key
          )
          ensure_replay_matches!(
            record.brand_id.to_s == authorization.brand_id.to_s &&
              record.custodian_actor_id.to_s == authorization.actor_id.to_s &&
              record.operating_day == operating_day &&
              record.opening_counted_amount == opening_amount &&
              opening_count&.actor_id.to_s == authorization.actor_id.to_s &&
              opening_count&.actual_amount == opening_amount &&
              opening_count&.reason == normalized_reason(reason)
          )
          snapshot(record)
        end

        def replay_count!(count, authorization:, actual_amount:, reason:)
          ensure_replay_matches!(
            count.brand_id.to_s == authorization.brand_id.to_s &&
              count.actor_id.to_s == authorization.actor_id.to_s &&
              count.actual_amount == actual_amount &&
              count.reason == normalized_reason(reason)
          )
          snapshot(count.cash_session_record)
        end

        def replay_close!(record, authorization:, forced:)
          ensure_replay_matches!(
            record.brand_id.to_s == authorization.brand_id.to_s &&
              record.closed_by_actor_id.to_s == authorization.actor_id.to_s &&
              record.forced_close == forced
          )
          snapshot(record)
        end

        def replay_force_close!(record, authorization:, actual_amount:, reason:)
          ensure_replay_matches!(
            record.brand_id.to_s == authorization.brand_id.to_s &&
              record.closed_by_actor_id.to_s == authorization.actor_id.to_s &&
              record.forced_close &&
              record.closing_counted_amount == actual_amount &&
              record.forced_close_reason == normalized_reason(reason)
          )
          snapshot(record)
        end

        def replay_disposition!(record, authorization:, classification:, reason:)
          ensure_replay_matches!(
            record.brand_id.to_s == authorization.brand_id.to_s &&
              record.disposed_by_actor_id.to_s == authorization.actor_id.to_s &&
              record.disposition == classification &&
              record.disposition_reason == normalized_reason(reason)
          )
          snapshot(record.cash_session_record)
        end

        def replay_handover_request!(record, authorization:, incoming_actor_id:, actual_amount:, reason:)
          ensure_replay_matches!(
            record.brand_id.to_s == authorization.brand_id.to_s &&
              record.outgoing_actor_id.to_s == authorization.actor_id.to_s &&
              record.incoming_actor_id.to_s == incoming_actor_id.to_s.downcase &&
              record.actual_amount == actual_amount &&
              record.reason == normalized_reason(reason)
          )
          snapshot(CashSessionRecord.find(record.outgoing_cash_session_id))
        end

        def replay_movement_authorization!(
          record, authorization:, movement_type:, direction:, amount:, source_classification:,
          reason:, evidence_digest:, discrepancy_id:
        )
          ensure_replay_matches!(
            record.brand_id.to_s == authorization.brand_id.to_s &&
              record.approved_by_actor_id.to_s == authorization.actor_id.to_s &&
              record.movement_type == movement_type &&
              record.direction == direction &&
              record.amount == amount &&
              record.source_classification == source_classification &&
              record.reason == reason &&
              record.approval_evidence_digest == evidence_digest &&
              record.cash_discrepancy_id.to_s == discrepancy_id.to_s
          )
          movement_authorization_snapshot(record)
        end

        def replay_source_movement!(
          record, brand_id:, branch_id:, actor_id:, movement_type:, amount:,
          source_type:, source_id:, evidence_digest:, occurred_at:
        )
          direction = movement_type == "cash_refund" ? -1 : 1
          ensure_replay_matches!(
            record.brand_id.to_s == brand_id.to_s &&
              record.branch_id.to_s == branch_id.to_s &&
              record.actor_id.to_s == actor_id.to_s &&
              record.movement_type == movement_type &&
              record.direction == direction &&
              record.amount == amount &&
              record.currency_code == "VND" &&
              record.source_type == source_type &&
              record.source_id.to_s == source_id.to_s &&
              record.evidence_digest == evidence_digest &&
              record.occurred_at == occurred_at
          )
          record
        end

        def ensure_replay_matches!(matches)
          return if matches

          raise Domain::Errors::RuleViolation.new(
            "idempotency_conflict", "Idempotency key was used with different cash operation input"
          )
        end

        def internal_idempotency_key(operation, record_id, request_key)
          "#{operation}:#{Digest::SHA256.hexdigest("#{record_id}:#{request_key}")}"
        end

        def require_reason!(value)
          text = normalized_reason(value)
          return if text && text.length <= 500

          raise Domain::Errors::RuleViolation.new("cash_variance_reason_required", "A bounded reason is required")
        end

        def normalized_reason(value)
          text = value.to_s.strip
          text.empty? ? nil : text
        end
      end
    end
  end
end
