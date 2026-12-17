module CashManagement
  module Application
    module UseCases
      class RecordSourceMovement
        SOURCE_TYPES = %w[payment_attempt refund_execution].freeze
        MOVEMENT_TYPES = %w[customer_receipt cash_refund].freeze

        def initialize(repository:)
          @repository = repository
        end

        def call(
          brand_id:, branch_id:, actor_id:, movement_type:, amount:, currency_code:,
          source_type:, source_id:, evidence_digest: nil, occurred_at:, authority_kind:
        )
          unless MOVEMENT_TYPES.include?(movement_type) && SOURCE_TYPES.include?(source_type) &&
              amount.is_a?(Integer) && amount.positive? && currency_code == "VND" &&
              occurred_at.is_a?(Time) &&
              %i[permission_profile brand_ownership].include?(authority_kind)
            raise Domain::Errors::RuleViolation.new(
              "cash_movement_invalid", "Cash source movement is invalid"
            )
          end

          repository.append_source_movement(
            brand_id: brand_id,
            branch_id: branch_id,
            actor_id: actor_id,
            movement_type: movement_type,
            amount: amount,
            source_type: source_type,
            source_id: source_id,
            evidence_digest: evidence_digest,
            authority_kind: authority_kind,
            occurred_at: occurred_at
          )
        end

        private

        attr_reader :repository
      end
    end
  end
end
