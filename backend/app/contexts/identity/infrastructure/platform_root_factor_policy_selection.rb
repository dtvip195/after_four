module Identity
  module Infrastructure
    class PlatformRootFactorPolicySelection
      ConfigurationError = Class.new(StandardError)
      DEVELOPMENT_ENVIRONMENT = "development"
      DEVELOPMENT_DATABASE = "after_four_development"
      DEVELOPMENT_POLICY_VERSION = "root-webauthn-dev-single-factor-v1"
      REQUIRED_MIGRATION_VERSION = 20_261_207_002_000

      class << self
        def resolve(flag_value:, environment:, database_name:)
          enabled = parse_flag(flag_value)
          return Domain::Policies::PlatformRootFactorPolicy.new unless enabled

          unless environment == DEVELOPMENT_ENVIRONMENT && database_name == DEVELOPMENT_DATABASE
            raise ConfigurationError,
              "Development Platform Root policy requires development/after_four_development"
          end

          Domain::Policies::DevelopmentPlatformRootFactorPolicy.new
        end

        def ensure_schema_ready!(policy:, migration_versions:)
          return unless policy.version == DEVELOPMENT_POLICY_VERSION
          return if migration_versions.include?(REQUIRED_MIGRATION_VERSION)

          raise ConfigurationError,
            "Development Platform Root policy requires migration 20261207002000"
        end

        private

        def parse_flag(value)
          return true if value == "true"
          return false if value == "false"

          raise ConfigurationError, "PLATFORM_ROOT_DEV_SINGLE_FACTOR_ENABLED must be true or false"
        end
      end
    end
  end
end
