require "digest"
require "json"

module Platform
  module RestoreControl
    module Domain
      class TargetGenerationAttestation
        VERSION = "after-four.restore-target.v1"
        SAFE_IDENTITY = /\A[A-Za-z0-9][A-Za-z0-9._:\/-]*\z/

        attr_reader :version, :target_identity, :target_generation, :environment_identity,
          :database_system_identity, :storage_identity, :postgresql_version, :observer_identity

        def initialize(target_identity:, target_generation:, environment_identity:, database_system_identity:,
          storage_identity:, postgresql_version:, observer_identity:, version: VERSION)
          raise ArgumentError, "invalid target attestation version" unless version == VERSION
          validate_identity(target_identity, "target identity")
          unless target_generation.is_a?(String) && target_generation.match?(RestoreAttempt::UUID)
            raise ArgumentError, "invalid target generation"
          end
          validate_identity(environment_identity, "environment identity")
          validate_identity(database_system_identity, "database system identity")
          validate_identity(storage_identity, "storage identity")
          validate_identity(observer_identity, "observer identity")
          unless postgresql_version.is_a?(String) && postgresql_version.match?(/\A[0-9]+(?:\.[0-9]+){1,3}\z/)
            raise ArgumentError, "invalid PostgreSQL version"
          end

          @version = version.dup.freeze
          @target_identity = target_identity.dup.freeze
          @target_generation = target_generation.dup.freeze
          @environment_identity = environment_identity.dup.freeze
          @database_system_identity = database_system_identity.dup.freeze
          @storage_identity = storage_identity.dup.freeze
          @postgresql_version = postgresql_version.dup.freeze
          @observer_identity = observer_identity.dup.freeze
          freeze
        end

        def self.from_h(value)
          attributes = value.transform_keys(&:to_s)
          new(
            version: attributes.fetch("version"),
            target_identity: attributes.fetch("target_identity"),
            target_generation: attributes.fetch("target_generation"),
            environment_identity: attributes.fetch("environment_identity"),
            database_system_identity: attributes.fetch("database_system_identity"),
            storage_identity: attributes.fetch("storage_identity"),
            postgresql_version: attributes.fetch("postgresql_version"),
            observer_identity: attributes.fetch("observer_identity")
          )
        end

        def to_h
          {
            "version" => version,
            "target_identity" => target_identity,
            "target_generation" => target_generation,
            "environment_identity" => environment_identity,
            "database_system_identity" => database_system_identity,
            "storage_identity" => storage_identity,
            "postgresql_version" => postgresql_version,
            "observer_identity" => observer_identity
          }.freeze
        end

        def fingerprint
          Digest::SHA256.hexdigest(JSON.generate(to_h))
        end

        def ==(other)
          other.instance_of?(self.class) && other.to_h == to_h
        end
        alias eql? ==

        def hash
          [ self.class, to_h ].hash
        end

        private

        def validate_identity(value, name)
          valid = value.is_a?(String) && value.length <= 240 && value.match?(SAFE_IDENTITY)
          raise ArgumentError, "invalid #{name}" unless valid
        end
      end
    end
  end
end
