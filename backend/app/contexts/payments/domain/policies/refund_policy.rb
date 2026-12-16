module Payments
  module Domain
    module Policies
      module RefundPolicy
        STATUSES = %w[requested approved execution_pending failed succeeded].freeze
        METHODS = %w[cash_manual bank_transfer_manual provider].freeze
        FAILURE_REASONS = %w[
          manual_payout_interrupted evidence_rejected provider_unavailable
        ].freeze
        TRANSITIONS = {
          [ "requested", "approve" ] => "approved",
          [ "approved", "execution_succeeded" ] => "succeeded",
          [ "approved", "execution_pending" ] => "execution_pending",
          [ "approved", "execution_failed" ] => "failed",
          [ "execution_pending", "execution_succeeded" ] => "succeeded",
          [ "execution_pending", "execution_failed" ] => "failed",
          [ "failed", "execution_succeeded" ] => "succeeded",
          [ "failed", "execution_pending" ] => "execution_pending",
          [ "failed", "execution_failed" ] => "failed"
        }.freeze

        module_function

        def refund_method(settlement_method)
          case settlement_method
          when "cash" then "cash_manual"
          when "bank_transfer" then "bank_transfer_manual"
          else "provider"
          end
        end

        def transition(status:, operation:)
          TRANSITIONS.fetch([ status, operation ])
        rescue KeyError
          raise Errors::RuleViolation.new(
            "refund_transition_invalid", "Refund cannot transition from its current status"
          )
        end

        def payment_status(refunded_amount:, successful_amount:)
          refunded = Integer(refunded_amount)
          successful = Integer(successful_amount)
          if refunded <= 0 || refunded > successful
            raise Errors::RuleViolation.new(
              "refund_amount_invalid", "Refund amount exceeds the refundable balance"
            )
          end

          refunded == successful ? "fully_refunded" : "partially_refunded"
        end

        def recovery_actions(status:, approval_authorized:, execution_authorized:)
          raise ArgumentError, "Refund status is invalid" unless STATUSES.include?(status)

          return [ "approve" ] if status == "requested" && approval_authorized
          return [ "execute" ] if execution_authorized &&
            %w[approved execution_pending failed].include?(status)

          []
        end

        def intervention_required?(status)
          raise ArgumentError, "Refund status is invalid" unless STATUSES.include?(status)

          %w[requested approved execution_pending failed].include?(status)
        end
      end
    end
  end
end
