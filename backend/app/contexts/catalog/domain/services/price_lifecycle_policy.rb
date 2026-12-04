module Catalog
  module Domain
    module Services
      class PriceLifecyclePolicy
        Result = Data.define(:allowed, :reason) do
          def allowed? = allowed
        end

        ALLOWED_STATUSES = {
          update: %w[draft],
          submit: %w[draft],
          publish: %w[submitted],
          cancel: %w[draft submitted]
        }.freeze

        def self.evaluate(status:, action:)
          statuses = ALLOWED_STATUSES.fetch(action)
          allowed = statuses.include?(status)
          reason = if allowed
            nil
          elsif action == :cancel && status == "published"
            :published_cancellation_authority_unresolved
          else
            :lifecycle_transition_not_allowed
          end
          Result.new(allowed:, reason:)
        rescue KeyError
          raise ArgumentError, "Price lifecycle action is unsupported"
        end
      end
    end
  end
end
