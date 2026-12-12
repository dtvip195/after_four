module CashManagement
  module Domain
    module Aggregates
      class CashSession
        STATUSES = %w[open counting discrepancy_review handover_pending closed].freeze
        DISPOSITIONS = %w[
          count_confirmed custody_exception source_evidence_missing linked_correction_required
        ].freeze
        UUID_FORMAT = Entities::CashMovement::UUID_FORMAT

        attr_reader :id, :organization_id, :branch_id, :drawer_id, :operating_day,
          :custodian_actor_id, :opening_amount, :status, :movements, :count_id,
          :counted_by_actor_id, :counted_amount, :variance_amount, :count_reason,
          :discrepancy_disposition, :disposition_reason, :disposition_actor_id,
          :opened_at, :counted_at, :disposed_at, :closed_by_actor_id, :closed_at

        def self.open(**attributes)
          new(**attributes, status: "open", movements: [])
        end

        def initialize(
          id:, organization_id:, branch_id:, drawer_id:, operating_day:,
          custodian_actor_id:, opening_amount:, opened_at:, status:, movements:,
          count_id: nil, counted_by_actor_id: nil, counted_amount: nil,
          variance_amount: nil, count_reason: nil, discrepancy_disposition: nil,
          disposition_reason: nil, disposition_actor_id: nil, counted_at: nil,
          disposed_at: nil, closed_by_actor_id: nil, closed_at: nil
        )
          @id = uuid(id, "Cash Session identity")
          @organization_id = uuid(organization_id, "Organization identity")
          @branch_id = uuid(branch_id, "Branch identity")
          @drawer_id = uuid(drawer_id, "Cash Drawer identity")
          @custodian_actor_id = uuid(custodian_actor_id, "Custodian identity")
          raise ArgumentError, "Operating Day is required" unless operating_day.is_a?(Date)
          raise ArgumentError, "Opening amount must be nonnegative" unless opening_amount.is_a?(Integer) && opening_amount >= 0
          raise ArgumentError, "Cash Session status is invalid" unless STATUSES.include?(status)
          raise ArgumentError, "Cash Session open time is required" unless opened_at.is_a?(Time)
          unless movements.is_a?(Array) && movements.all? { |movement| movement.is_a?(Entities::CashMovement) }
            raise ArgumentError, "Cash Session movements are invalid"
          end

          @operating_day = operating_day
          @opening_amount = opening_amount
          @opened_at = opened_at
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
          @counted_at = counted_at
          @disposed_at = disposed_at
          @closed_by_actor_id = optional_uuid(closed_by_actor_id, "Closing actor identity")
          @closed_at = closed_at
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

        def begin_count!(actor_id:, at:)
          unless status == "open" && uuid(actor_id, "Counting actor identity") == custodian_actor_id
            raise Errors::RuleViolation.new(
              "cash_count_not_allowed", "Only the current custodian may begin the Cash Session count"
            )
          end
          raise ArgumentError, "Count time is required" unless at.is_a?(Time)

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
          raise ArgumentError, "Count time is required" unless at.is_a?(Time)

          @count_id = uuid(count_id, "Cash Count identity")
          @counted_by_actor_id = actor
          @counted_amount = actual_amount
          @variance_amount = variance
          @count_reason = normalized_reason.empty? ? nil : normalized_reason.freeze
          @counted_at = at
          @status = variance.zero? ? "counting" : "discrepancy_review"
          self
        end

        def disposition!(actor_id:, authority_kind:, classification:, reason:, at:)
          unless status == "discrepancy_review" && authority_kind == :owner && DISPOSITIONS.include?(classification)
            raise Errors::RuleViolation.new("cash_disposition_not_allowed", "Owner disposition is required")
          end
          normalized_reason = reason.to_s.strip
          if normalized_reason.empty?
            raise Errors::RuleViolation.new("cash_disposition_reason_required", "Disposition reason is required")
          end
          raise ArgumentError, "Disposition time is required" unless at.is_a?(Time)

          @discrepancy_disposition = classification.freeze
          @disposition_reason = normalized_reason.freeze
          @disposition_actor_id = uuid(actor_id, "Disposition actor identity")
          @disposed_at = at
          self
        end

        def close!(actor_id:, authority_kind:, at:)
          unless %i[owner branch_manager].include?(authority_kind)
            raise Errors::RuleViolation.new("cash_close_not_allowed", "Cash Session close authority is required")
          end
          if counted_amount.nil?
            raise Errors::RuleViolation.new("cash_count_required", "A Cash count is required before close")
          end
          if variance_amount != 0 && discrepancy_disposition.nil?
            raise Errors::RuleViolation.new("cash_disposition_required", "Owner disposition is required before close")
          end
          raise ArgumentError, "Close time is required" unless at.is_a?(Time)

          @closed_by_actor_id = uuid(actor_id, "Closing actor identity")
          @closed_at = at
          @status = "closed"
          self
        end

        private

        def uuid(value, label)
          canonical = value.to_s.downcase
          raise ArgumentError, "#{label} must be a UUID" unless canonical.match?(UUID_FORMAT)

          canonical.freeze
        end

        def optional_uuid(value, label)
          value.nil? ? nil : uuid(value, label)
        end
      end
    end
  end
end
