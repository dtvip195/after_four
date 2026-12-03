module Platform
  module BackgroundJobs
    module Infrastructure
      class IntegrationProbeJob < ActiveJob::Base
        UUID_PATTERN = /\A[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\z/i

        queue_as :platform_low
        sidekiq_options retry: 3, backtrace: 5

        def perform(probe_id)
          unless probe_id.is_a?(String) && probe_id.match?(UUID_PATTERN)
            raise ArgumentError, "probe_id must be a UUID string"
          end

          probe_id
        end
      end
    end
  end
end
