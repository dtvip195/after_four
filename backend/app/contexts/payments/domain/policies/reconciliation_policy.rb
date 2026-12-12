module Payments
  module Domain
    module Policies
      module ReconciliationPolicy
        CLASSIFICATIONS = %w[
          claim_only unmatched underpayment exact overpayment duplicate conflict
        ].freeze
        SOURCES = %w[customer_claim bank_observation].freeze
        DECISION_REASONS = {
          "rejected" => %w[
            evidence_unverified amount_discrepancy duplicate_or_conflicting_evidence
            operator_review_completed
          ].freeze,
          "reopened" => %w[new_evidence_expected review_correction].freeze
        }.freeze
        STATUSES = %w[open approved rejected].freeze
        TRANSITIONS = {
          [ "open", "approved" ] => "approved",
          [ "open", "rejected" ] => "rejected",
          [ "rejected", "reopened" ] => "open"
        }.freeze

        module_function

        def classify(
          source_type:, amount:, currency_code:, target_amount:, target_currency_code:,
          duplicate_reference: false, conflicting_reference: false
        )
          raise ArgumentError, "Payment evidence source is invalid" unless SOURCES.include?(source_type)
          return "claim_only" if source_type == "customer_claim"
          return "conflict" if conflicting_reference || currency_code.to_s.upcase != target_currency_code
          return "duplicate" if duplicate_reference
          return "underpayment" if Integer(amount) < Integer(target_amount)
          return "overpayment" if Integer(amount) > Integer(target_amount)

          "exact"
        end

        def settlement_eligible?(source_type:, classification:)
          source_type == "bank_observation" && classification == "exact"
        end

        def valid_decision_reason?(decision:, reason_code:)
          DECISION_REASONS.fetch(decision, []).include?(reason_code)
        end

        def transition(status:, decision:)
          TRANSITIONS.fetch([ status, decision ])
        rescue KeyError
          raise Errors::RuleViolation.new(
            "reconciliation_transition_invalid", "Reconciliation Case cannot transition"
          )
        end

        def recovery_actions(status:, source_type:, classification:)
          validate_recovery_state!(status, source_type, classification)
          return [ "reopen" ] if status == "rejected"
          return [] if status == "approved"
          return %w[approve reject] if settlement_eligible?(
            source_type: source_type,
            classification: classification
          )

          [ "reject" ]
        end

        def intervention_required?(status)
          raise ArgumentError, "Reconciliation status is invalid" unless STATUSES.include?(status)

          status == "open" || status == "rejected"
        end

        def validate_recovery_state!(status, source_type, classification)
          valid = STATUSES.include?(status) && SOURCES.include?(source_type) &&
            CLASSIFICATIONS.include?(classification)
          raise ArgumentError, "Reconciliation recovery state is invalid" unless valid
        end
        private_class_method :validate_recovery_state!
      end
    end
  end
end
