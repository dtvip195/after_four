module CashManagement
  module Domain
    module Aggregates
      class CashSession
        STATUSES = %w[open counting discrepancy_review handover_pending closed].freeze
        DISPOSITIONS = %w[
          count_confirmed custody_exception source_evidence_missing linked_correction_required
        ].freeze
        UUID_FORMAT = Entities::CashMovement::UUID_FORMAT

        attr_reader :id, :brand_id, :branch_id, :drawer_id, :operating_day,
          :custodian_actor_id, :opening_amount, :status, :movements, :count_id,
          :counted_by_actor_id, :counted_amount, :variance_amount, :count_reason,
          :discrepancy_disposition, :disposition_reason, :disposition_actor_id,
          :forced_close, :forced_close_reason, :opened_at, :counted_at, :disposed_at,
          :closed_by_actor_id, :closed_at

        def self.open(**attributes)
          new(**attributes, status: "open", movements: [])
        end

        def initialize(
          id:, brand_id:, branch_id:, drawer_id:, operating_day:,
          custodian_actor_id:, opening_amount:, opened_at:, status:, movements:,
          count_id: nil, counted_by_actor_id: nil, counted_amount: nil,
          variance_amount: nil, count_reason: nil, discrepancy_disposition: nil,
          disposition_reason: nil, disposition_actor_id: nil, counted_at: nil,
          disposed_at: nil, forced_close: false, forced_close_reason: nil,
          closed_by_actor_id: nil, closed_at: nil
        )
          @id = uuid(id, "Cash Session identity")
          @brand_id = uuid(brand_id, "Brand identity")
          @branch_id = uuid(branch_id, "Branch identity")
          @drawer_id = uuid(drawer_id, "Cash Drawer identity")
          @custodian_actor_id = uuid(custodian_actor_id, "Custodian identity")
          raise ArgumentError, "Operating Day is required" unless operating_day.is_a?(Date)
          raise ArgumentError, "Opening amount must be nonnegative" unless opening_amount.is_a?(Integer) && opening_amount >= 0
          raise ArgumentError, "Cash Session status is invalid" unless STATUSES.include?(status)
          unless movements.is_a?(Array) && movements.all? { |movement| movement.is_a?(Entities::CashMovement) }
            raise ArgumentError, "Cash Session movements are invalid"
          end

          @operating_day = operating_day
          @opening_amount = opening_amount
          @opened_at = timestamp(opened_at, "Cash Session open time")
          @status = status
          @movements = movements.dup.freeze
          @count_id = optional_uuid(count_id, "Cash Count identity")
          @counted_by_actor_id = optional_uuid(counted_by_actor_id, "Counting actor identity")
          @counted_amount = counted_amount
          @variance_amount = variance_amount
          @count_reason = count_reason
          @discrepancy_disposition = discrepancy_disposition
          @disposition_reason = disposition_reason
          @disposition_actor_id = optional_uuid(disposition_actor_id, "Disposition actor identity")
          @counted_at = optional_timestamp(counted_at, "Count time")
          @disposed_at = optional_timestamp(disposed_at, "Disposition time")
          @forced_close = forced_close == true
          @forced_close_reason = forced_close_reason
          @closed_by_actor_id = optional_uuid(closed_by_actor_id, "Closing actor identity")
          @closed_at = optional_timestamp(closed_at, "Close time")
        end

        def expected_amount
          opening_amount + movements.sum(&:signed_amount)
        end

        def append_movement!(movement_id:, movement_type:, amount:, occurred_at:, direction: nil)
          unless status == "open"
            raise Errors::RuleViolation.new(
              "cash_session_not_open", "Cash Movement requires an open Cash Session"
            )
          end
          movement = Entities::CashMovement.new(
            id: movement_id,
            movement_type: movement_type,
            amount: amount,
            occurred_at: occurred_at,
            direction: direction
          )
          @movements = (movements + [ movement ]).freeze
          movement
        end

        def begin_count!(actor_id:, at:, unresolved_discrepancy: false)
          unless status == "open" && uuid(actor_id, "Counting actor identity") == custodian_actor_id
            raise Errors::RuleViolation.new(
              "cash_count_not_allowed", "Only the current custodian may begin the Cash Session count"
            )
          end
          if unresolved_discrepancy
            raise Errors::RuleViolation.new(
              "cash_disposition_required", "An explicit cash-disposition grant is required before cash custody may continue"
            )
          end
          timestamp(at, "Count time")

          @status = "counting"
          self
        end

        def record_count!(count_id:, actor_id:, actual_amount:, reason:, at:)
          unless status == "counting"
            raise Errors::RuleViolation.new("cash_count_not_allowed", "Cash Session is not counting")
          end
          actor = uuid(actor_id, "Counting actor identity")
          unless actor == custodian_actor_id
            raise Errors::RuleViolation.new("cash_count_not_allowed", "Only the current custodian may record the count")
          end
          unless actual_amount.is_a?(Integer) && actual_amount >= 0
            raise Errors::RuleViolation.new("cash_count_invalid", "Cash count must be nonnegative")
          end
          variance = actual_amount - expected_amount
          normalized_reason = reason.to_s.strip
          if variance != 0 && normalized_reason.empty?
            raise Errors::RuleViolation.new("cash_variance_reason_required", "A reason is required for nonzero variance")
          end
          counted_at = timestamp(at, "Count time")

          @count_id = uuid(count_id, "Cash Count identity")
          @counted_by_actor_id = actor
          @counted_amount = actual_amount
          @variance_amount = variance
          @count_reason = normalized_reason.empty? ? nil : normalized_reason.freeze
          @counted_at = counted_at
          @status = variance.zero? ? "counting" : "discrepancy_review"
          self
        end

        def disposition!(actor_id:, authority_kind:, classification:, reason:, at:)
          disposable_status = %w[open discrepancy_review handover_pending].include?(status) ||
            (status == "closed" && forced_close)
          unless disposable_status && operational_authority?(authority_kind) && DISPOSITIONS.include?(classification)
            raise Errors::RuleViolation.new(
              "cash_disposition_not_allowed", "An explicit cash-disposition grant is required"
            )
          end
          normalized_reason = bounded_reason!(
            reason,
            code: "cash_disposition_reason_required",
            message: "Disposition reason is required"
          )
          disposed_at = timestamp(at, "Disposition time")

          @discrepancy_disposition = classification.freeze
          @disposition_reason = normalized_reason.freeze
          @disposition_actor_id = uuid(actor_id, "Disposition actor identity")
          @disposed_at = disposed_at
          self
        end

        def close!(actor_id:, authority_kind:, at:, unresolved_discrepancy: false)
          unless operational_authority?(authority_kind)
            raise Errors::RuleViolation.new("cash_close_not_allowed", "Cash Session close authority is required")
          end
          unless %w[counting discrepancy_review].include?(status) && !counted_amount.nil?
            raise Errors::RuleViolation.new("cash_count_required", "A Cash count is required before close")
          end
          if unresolved_discrepancy || (variance_amount != 0 && discrepancy_disposition.nil?)
            raise Errors::RuleViolation.new(
              "cash_disposition_required", "An explicit cash-disposition grant is required before close"
            )
          end
          closed_at = timestamp(at, "Close time")

          @closed_by_actor_id = uuid(actor_id, "Closing actor identity")
          @closed_at = closed_at
          @status = "closed"
          self
        end

        def force_close!(actor_id:, authority_kind:, actual_amount:, reason:, at:)
          unless operational_authority?(authority_kind)
            raise Errors::RuleViolation.new(
              "cash_force_close_not_allowed", "An explicit force-close grant is required"
            )
          end
          unless %w[open counting discrepancy_review handover_pending].include?(status)
            raise Errors::RuleViolation.new("cash_force_close_not_allowed", "Cash Session cannot be forced closed")
          end
          unless actual_amount.is_a?(Integer) && actual_amount >= 0
            raise Errors::RuleViolation.new("cash_count_invalid", "Cash count must be nonnegative")
          end
          normalized_reason = bounded_reason!(reason)
          closed_at = timestamp(at, "Close time")

          @counted_by_actor_id = uuid(actor_id, "Closing actor identity")
          @counted_amount = actual_amount
          @variance_amount = actual_amount - expected_amount
          @count_reason = normalized_reason
          @counted_at = closed_at
          @forced_close = true
          @forced_close_reason = normalized_reason
          @closed_by_actor_id = @counted_by_actor_id
          @closed_at = closed_at
          @status = "closed"
          self
        end

        def request_handover!(outgoing_actor_id:, incoming_actor_id:, actual_amount:, reason:,
          unresolved_discrepancy:, at:)
          outgoing = uuid(outgoing_actor_id, "Outgoing custodian identity")
          incoming = begin
            uuid(incoming_actor_id, "Incoming custodian identity")
          rescue ArgumentError
            raise Errors::RuleViolation.new(
              "cash_handover_actor_invalid", "Incoming custodian must be different"
            )
          end
          unless status == "open" && outgoing == custodian_actor_id
            raise Errors::RuleViolation.new("cash_handover_not_allowed", "Current custodian is required")
          end
          if unresolved_discrepancy
            raise Errors::RuleViolation.new(
              "cash_disposition_required", "An explicit cash-disposition grant is required before cash custody may continue"
            )
          end
          if incoming == outgoing
            raise Errors::RuleViolation.new("cash_handover_actor_invalid", "Incoming custodian must be different")
          end
          unless actual_amount.is_a?(Integer) && actual_amount >= 0
            raise Errors::RuleViolation.new("cash_count_invalid", "Cash count must be nonnegative")
          end
          variance = actual_amount - expected_amount
          normalized_reason = reason.to_s.strip
          if variance != 0 && normalized_reason.empty?
            raise Errors::RuleViolation.new(
              "cash_variance_reason_required", "A reason is required for nonzero variance"
            )
          end
          counted_at = timestamp(at, "Handover time")

          @counted_by_actor_id = outgoing
          @counted_amount = actual_amount
          @variance_amount = variance
          @count_reason = normalized_reason.empty? ? nil : normalized_reason.freeze
          @counted_at = counted_at
          @status = "handover_pending"
          self
        end

        def accept_handover!(actor_id:, expected_incoming_actor_id:, unresolved_discrepancy:, at:)
          actor = uuid(actor_id, "Incoming custodian identity")
          expected_actor = uuid(expected_incoming_actor_id, "Named incoming custodian identity")
          unless status == "handover_pending" && actor == expected_actor
            raise Errors::RuleViolation.new(
              "cash_handover_not_allowed", "Named incoming custodian is required"
            )
          end
          if unresolved_discrepancy
            raise Errors::RuleViolation.new(
              "cash_disposition_required", "An explicit cash-disposition grant is required before handover acceptance"
            )
          end
          closed_at = timestamp(at, "Handover acceptance time")

          @closed_by_actor_id = actor
          @closed_at = closed_at
          @status = "closed"
          self
        end

        def authorize_manual_movement!(movement_type:, direction:, linked_discrepancy_disposition:)
          unless status == "open"
            raise Errors::RuleViolation.new(
              "cash_session_not_open", "Movement authorization requires an open Cash Session"
            )
          end
          valid = if movement_type == "top_up"
            direction == 1 && linked_discrepancy_disposition.nil?
          elsif movement_type == "correction"
            [ -1, 1 ].include?(direction) &&
              linked_discrepancy_disposition == "linked_correction_required"
          else
            false
          end
          return self if valid

          raise Errors::RuleViolation.new(
            "cash_movement_invalid", "Cash movement authorization is invalid"
          )
        end

        def validate_movement_execution!(authorized_cash_session_id:, approver_actor_id:,
          executor_actor_id:)
          executor = uuid(executor_actor_id, "Movement executor identity")
          unless status == "open" && uuid(
            authorized_cash_session_id, "Authorized Cash Session identity"
          ) == id && executor == custodian_actor_id
            raise Errors::RuleViolation.new(
              "cash_movement_execution_not_allowed", "Current custodian must execute this movement"
            )
          end
          if uuid(approver_actor_id, "Movement approver identity") == executor
            raise Errors::RuleViolation.new(
              "cash_movement_separation_required", "Movement approver and executor must be different actors"
            )
          end
          self
        end

        def append_source_movement!(movement_id:, movement_type:, amount:, actor_id:, authority_kind:,
          occurred_at:)
          actor = uuid(actor_id, "Movement actor identity")
          unless status == "open"
            raise Errors::RuleViolation.new(
              "cash_session_required", "An open Cash Session is required for cash movement"
            )
          end
          if movement_type == "cash_refund" && actor != custodian_actor_id &&
              !operational_authority?(authority_kind)
            raise Errors::RuleViolation.new(
              "cash_refund_custody_required",
              "Cash Refund executor must be the current custodian or have the explicit recovery grant"
            )
          end
          append_movement!(
            movement_id:,
            movement_type:,
            amount:,
            direction: movement_type == "cash_refund" ? -1 : 1,
            occurred_at:
          )
        end

        private

        def operational_authority?(value)
          %i[permission_profile brand_ownership].include?(value)
        end

        def uuid(value, label)
          canonical = value.to_s.downcase
          raise ArgumentError, "#{label} must be a UUID" unless canonical.match?(UUID_FORMAT)

          canonical.freeze
        end

        def optional_uuid(value, label)
          value.nil? ? nil : uuid(value, label)
        end

        def timestamp(value, label)
          converted =
            if value.is_a?(Time)
              value
            elsif value&.respond_to?(:to_time)
              value.to_time
            end
          raise ArgumentError, "#{label} is required" unless converted.is_a?(Time)

          converted
        end

        def optional_timestamp(value, label)
          value.nil? ? nil : timestamp(value, label)
        end

        def bounded_reason!(value, code: "cash_variance_reason_required",
          message: "A bounded reason is required")
          normalized = value.to_s.strip
          unless normalized.length.between?(1, 500)
            raise Errors::RuleViolation.new(code, message)
          end

          normalized.freeze
        end
      end
    end
  end
end
