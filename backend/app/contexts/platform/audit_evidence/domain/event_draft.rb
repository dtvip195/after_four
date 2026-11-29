module Platform
  module AuditEvidence
    module Domain
      class EventDraft
        ATTEMPT_KEY = /\A[A-Za-z0-9][A-Za-z0-9._:\/-]*\z/
        MACHINE_IDENTIFIER = Registration::MACHINE_IDENTIFIER
        METADATA_KEY = /\A[a-z][a-z0-9_]*\z/
        METADATA_VALUE_TYPES = [ String, Integer, Float, TrueClass, FalseClass ].freeze

        attr_reader :stable_attempt_key, :occurred_at, :target_type, :target_id,
          :correlation_id, :causation_id, :outcome, :metadata

        def initialize(stable_attempt_key:, occurred_at:, target_type:, target_id:, correlation_id:, causation_id:,
          outcome:, metadata:)
          validate_attempt_key(stable_attempt_key)
          validate_time(occurred_at)
          validate_target(target_type, target_id)
          validate_machine_identifier(outcome, 24, "outcome")
          validate_metadata(metadata)

          @stable_attempt_key = stable_attempt_key.dup.freeze
          @occurred_at = occurred_at.dup.freeze
          @target_type = target_type&.dup&.freeze
          @target_id = target_id && UuidReference.new(target_id)
          @correlation_id = correlation_id && UuidReference.new(correlation_id)
          @causation_id = causation_id && UuidReference.new(causation_id)
          @outcome = outcome.dup.freeze
          @metadata = metadata.transform_keys(&:dup).transform_values { |value| value.is_a?(String) ? value.dup.freeze : value }.freeze
          freeze
        end

        private

        def validate_attempt_key(value)
          unless value.is_a?(String) && value.length <= 255 && value.match?(ATTEMPT_KEY)
            raise ArgumentError, "invalid stable attempt key"
          end
        end

        def validate_time(value)
          raise ArgumentError, "occurred_at must be a finite Time" unless value.is_a?(Time) && value.to_f.finite?
        end

        def validate_target(type, id)
          raise ArgumentError, "target type and id must be paired" unless type.nil? == id.nil?

          validate_machine_identifier(type, 120, "target_type") if type
          UuidReference.new(id) if id
        end

        def validate_machine_identifier(value, maximum_length, name)
          unless value.is_a?(String) && value.length <= maximum_length && value.match?(MACHINE_IDENTIFIER)
            raise ArgumentError, "invalid #{name}"
          end
        end

        def validate_metadata(value)
          raise ArgumentError, "metadata must be a Hash" unless value.instance_of?(Hash)

          valid = value.all? do |key, item|
            key.is_a?(String) && key.match?(METADATA_KEY) && METADATA_VALUE_TYPES.any? { |type| item.is_a?(type) }
          end
          raise ArgumentError, "metadata must contain approved scalar shapes" unless valid
        end
      end
    end
  end
end
