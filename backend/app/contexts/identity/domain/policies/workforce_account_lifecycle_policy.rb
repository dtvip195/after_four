module Identity
  module Domain
    module Policies
      class WorkforceAccountLifecyclePolicy
        STATUSES = %w[active suspended deactivated].freeze

        def normalize_status(value)
          status = value.to_s
          raise ArgumentError, "unsupported workforce account status" unless STATUSES.include?(status)

          status
        end

        def transition_allowed?(from:, to:)
          current = normalize_status(from)
          target = normalize_status(to)
          return true if current == target
          return target == "active" if current == "deactivated"

          %w[active suspended].include?(current)
        end
      end
    end
  end
end
