module Platform
  module Notifications
    module Application
      class DispatchEmailDelivery
        MAXIMUM_ATTEMPTS = 5
        RETRY_BACKOFF = [ 1.minute, 5.minutes, 15.minutes, 1.hour, 4.hours ].freeze

        def initialize(store:, provider:, clock: -> { Time.now.utc })
          @store = store
          @provider = provider
          @clock = clock
        end

        def call(delivery_id:)
          started_at = clock.call.utc
          claim = store.claim_delivery(delivery_id:, now: started_at)
          return :not_due unless claim

          receipt = provider.deliver(claim:)
          store.record_submitted(claim:, receipt:, now: clock.call.utc)
          :submitted
        rescue Errors::ProviderPermanent => error
          record_failure(claim, :permanent_failure, error)
        rescue Errors::ProviderUncertain => error
          record_failure(claim, retry_classification(claim, :uncertain), error)
        rescue Errors::ProviderRetryable => error
          record_failure(claim, retry_classification(claim, :retryable_failure), error)
        end

        private

        attr_reader :store, :provider, :clock

        def retry_classification(claim, classification)
          claim.attempt_number >= MAXIMUM_ATTEMPTS ? :permanent_failure : classification
        end

        def record_failure(claim, classification, error)
          raise error unless claim

          now = clock.call.utc
          retry_at = if %i[retryable_failure uncertain].include?(classification)
            now + RETRY_BACKOFF.fetch(claim.attempt_number - 1)
          end
          store.record_failure(
            claim:,
            classification:,
            error_code: error.class.name.demodulize.underscore.first(80),
            retry_at:,
            now:
          )
          classification
        end
      end
    end
  end
end
