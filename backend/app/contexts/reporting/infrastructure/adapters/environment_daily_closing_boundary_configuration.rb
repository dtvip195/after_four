require "json"

module Reporting
  module Infrastructure
    module Adapters
      class EnvironmentDailyClosingBoundaryConfiguration
        include Application::Ports::DailyClosingBoundaryConfiguration

        ENVIRONMENT_KEY = "AFTER_FOUR_DAILY_CLOSE_CUTOFFS_JSON"
        MAXIMUM_BYTES = 32_768
        UUID_PATTERN = Application::Contracts::DailyClosingAuthorization::UUID_PATTERN

        def initialize(environment: ENV)
          @environment = environment
        end

        def cutoff_minutes(branch_id:)
          branch = branch_id.to_s.downcase
          invalid! unless branch.match?(UUID_PATTERN)
          raw = environment[ENVIRONMENT_KEY]
          return 0 if raw.nil? || raw.empty?

          invalid! if raw.bytesize > MAXIMUM_BYTES
          values = JSON.parse(raw)
          invalid! unless values.is_a?(Hash)
          values.each do |key, value|
            invalid! unless key.is_a?(String) && key == key.downcase && key.match?(UUID_PATTERN)
            invalid! unless value.is_a?(Integer) && value.between?(0, 1439)
          end
          values.fetch(branch, 0)
        rescue JSON::ParserError
          invalid!
        end

        private

        attr_reader :environment

        def invalid!
          raise Domain::Errors::RuleViolation.new(
            "daily_closing_configuration_invalid",
            "Daily Closing boundary configuration is invalid"
          )
        end
      end
    end
  end
end
