module BrandManagement
  module Domain
    module Policies
      class DirectoryLifecyclePolicy
        STATUSES = %w[active suspended closed].freeze

        def normalize_status(value)
          status = value.to_s
          raise ArgumentError, "unsupported directory status" unless STATUSES.include?(status)

          status
        end

        def transition_allowed?(from:, to:)
          current = normalize_status(from)
          target = normalize_status(to)
          current != "closed" || target == "closed"
        end
      end
    end
  end
end
