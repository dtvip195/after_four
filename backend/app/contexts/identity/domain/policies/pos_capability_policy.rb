module Identity
  module Domain
    module Policies
      class PosCapabilityPolicy
        class Outcome
          attr_reader :value

          def initialize(value)
            @value = value.freeze
            freeze
          end

          private_class_method :new
        end

        ALLOW_IN_POLICY = Outcome.__send__(:new, "ALLOW_IN_POLICY")
        DENY = Outcome.__send__(:new, "DENY")
        NOT_IMPLEMENTED = Outcome.__send__(:new, "NOT_IMPLEMENTED")

        ORGANIZATION_SCOPE = :organization
        EXACT_BRANCH_SCOPE = :exact_branch

        STAFF_CAPABILITIES = [
          ValueObjects::PosCapability::CATALOG_MENU_READ,
          ValueObjects::PosCapability::CATALOG_AVAILABILITY_READ,
          ValueObjects::PosCapability::ORDERS_READ,
          ValueObjects::PosCapability::ORDERS_CREATE,
          ValueObjects::PosCapability::ORDERS_UPDATE,
          ValueObjects::PosCapability::ORDERS_CONFIRM,
          ValueObjects::PosCapability::ORDERS_HOLD,
          ValueObjects::PosCapability::ORDERS_EXCEPTIONS_READ,
          ValueObjects::PosCapability::ORDERS_CANCEL,
          ValueObjects::PosCapability::PAYMENTS_READ,
          ValueObjects::PosCapability::PAYMENTS_CASH_CONFIRM,
          ValueObjects::PosCapability::PAYMENTS_EVIDENCE_SUBMIT,
          ValueObjects::PosCapability::CASH_SESSIONS_READ,
          ValueObjects::PosCapability::CASH_SESSIONS_OPEN,
          ValueObjects::PosCapability::CASH_SESSIONS_COUNT,
          ValueObjects::PosCapability::CASH_SESSIONS_HANDOVER,
          ValueObjects::PosCapability::CASH_MOVEMENTS_EXECUTE,
          ValueObjects::PosCapability::PREPARATION_DISPATCH_READ,
          ValueObjects::PosCapability::PREPARATION_WORK_READ,
          ValueObjects::PosCapability::PREPARATION_WORK_EXECUTE,
          ValueObjects::PosCapability::PREPARATION_HANDOFF_READ,
          ValueObjects::PosCapability::PREPARATION_HANDOFF_EXECUTE,
          ValueObjects::PosCapability::PRINT_JOBS_READ,
          ValueObjects::PosCapability::PRINT_JOBS_EXECUTE,
          ValueObjects::PosCapability::PREPARATION_REMAKES_READ,
          ValueObjects::PosCapability::PREPARATION_REMAKES_REQUEST,
          ValueObjects::PosCapability::PREPARATION_REMAKES_EXECUTE,
          ValueObjects::PosCapability::INVENTORY_READ,
          ValueObjects::PosCapability::INVENTORY_RECORD,
          ValueObjects::PosCapability::CUSTOMERS_READ,
          ValueObjects::PosCapability::CUSTOMERS_REGISTER,
          ValueObjects::PosCapability::CUSTOMERS_ASSOCIATE,
          ValueObjects::PosCapability::CUSTOMERS_SERVICE,
          ValueObjects::PosCapability::LOYALTY_READ,
          ValueObjects::PosCapability::LOYALTY_REDEEM
        ].freeze

        SENSITIVE_CAPABILITIES = [
          ValueObjects::PosCapability::ORDERS_CANCEL_APPROVE,
          ValueObjects::PosCapability::ORDERS_EXCEPTIONS_CLOSE,
          ValueObjects::PosCapability::PAYMENTS_BANK_OBSERVE,
          ValueObjects::PosCapability::PAYMENTS_RECONCILIATION_APPROVE,
          ValueObjects::PosCapability::PAYMENTS_REFUND_APPROVE,
          ValueObjects::PosCapability::PAYMENTS_REFUND_EXECUTE,
          ValueObjects::PosCapability::CASH_SESSIONS_FORCE_CLOSE,
          ValueObjects::PosCapability::CASH_DISCREPANCIES_DISPOSE,
          ValueObjects::PosCapability::CASH_MOVEMENTS_AUTHORIZE,
          ValueObjects::PosCapability::PREPARATION_REMAKES_APPROVE,
          ValueObjects::PosCapability::REPORTING_DAILY_CLOSE_FINALIZE,
          ValueObjects::PosCapability::INVENTORY_APPROVE,
          ValueObjects::PosCapability::CUSTOMERS_MANAGE,
          ValueObjects::PosCapability::LOYALTY_ADJUST_APPROVE
        ].freeze

        def evaluate(
          capability:,
          role:,
          scope:,
          session_mfa_satisfied:,
          action_level_step_up_required:,
          action_level_step_up_satisfied: false
        )
          return DENY unless ValueObjects::PosCapability.registered?(capability)
          return DENY unless ValueObjects::RoleCode.registered?(role)
          return DENY unless valid_scope?(scope)
          return DENY unless boolean?(session_mfa_satisfied)
          return DENY unless boolean?(action_level_step_up_required)
          return DENY unless boolean?(action_level_step_up_satisfied)
          return DENY if action_level_step_up_required && !action_level_step_up_satisfied

          if ValueObjects::RoleCode::OWNER.equal?(role) &&
              ORGANIZATION_SCOPE.equal?(scope) && session_mfa_satisfied
            ALLOW_IN_POLICY
          elsif ValueObjects::RoleCode::BRANCH_MANAGER.equal?(role) &&
              EXACT_BRANCH_SCOPE.equal?(scope) && session_mfa_satisfied
            ALLOW_IN_POLICY
          elsif ValueObjects::RoleCode::STAFF.equal?(role) &&
              EXACT_BRANCH_SCOPE.equal?(scope) && staff_capability?(capability)
            ALLOW_IN_POLICY
          else
            DENY
          end
        end

        def sensitive_capability?(candidate)
          SENSITIVE_CAPABILITIES.any? { |capability| capability.equal?(candidate) }
        end

        def activation_outcome(capability:)
          return DENY unless ValueObjects::PosCapability.registered?(capability)

          NOT_IMPLEMENTED
        end

        private

        def valid_scope?(scope)
          ORGANIZATION_SCOPE.equal?(scope) || EXACT_BRANCH_SCOPE.equal?(scope)
        end

        def boolean?(value)
          true.equal?(value) || false.equal?(value)
        end

        def staff_capability?(candidate)
          STAFF_CAPABILITIES.any? { |capability| capability.equal?(candidate) }
        end
      end
    end
  end
end
