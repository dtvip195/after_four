module Platform
  module Notifications
    module Application
      class ProcessProviderWebhook
        def initialize(verifier:, store:, clock: -> { Time.now.utc })
          @verifier = verifier
          @store = store
          @clock = clock
        end

        def call(payload:, headers:)
          event = verifier.verify(payload:, headers:)
          raise Errors::InvalidWebhook unless event.is_a?(Contracts::ProviderEvent)

          store.apply_provider_event(event:, now: clock.call.utc)
        rescue JSON::ParserError, KeyError, ArgumentError, TypeError
          raise Errors::InvalidWebhook
        end

        private

        attr_reader :verifier, :store, :clock
      end
    end
  end
end
