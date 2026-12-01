module Platform
  module AuditEvidence
    module Application
      module Contracts
        class OrganizationEvent
          attr_reader :event_id, :organization_reference, :registration_id,
            :producer_key, :event_type, :event_version, :occurred_at,
            :recorded_at, :actor_user_id, :actor_session_id, :correlation_id,
            :causation_id, :target_type, :target_id, :outcome,
            :stable_attempt_key, :metadata

          def initialize(**attributes)
            @event_id = uuid(attributes.fetch(:event_id))
            @organization_reference = Domain::OrganizationReference.new(attributes.fetch(:organization_id))
            @registration_id = uuid(attributes.fetch(:registration_id))
            @producer_key = text(attributes.fetch(:producer_key), :producer_key)
            @event_type = text(attributes.fetch(:event_type), :event_type)
            @event_version = attributes.fetch(:event_version)
            @occurred_at = timestamp(attributes.fetch(:occurred_at), :occurred_at)
            @recorded_at = timestamp(attributes.fetch(:recorded_at), :recorded_at)
            @actor_user_id = uuid(attributes.fetch(:actor_user_id))
            @actor_session_id = optional_uuid(attributes.fetch(:actor_session_id))
            @correlation_id = optional_uuid(attributes.fetch(:correlation_id))
            @causation_id = optional_uuid(attributes.fetch(:causation_id))
            @target_type = optional_text(attributes.fetch(:target_type), :target_type)
            @target_id = optional_uuid(attributes.fetch(:target_id))
            @outcome = text(attributes.fetch(:outcome), :outcome)
            @stable_attempt_key = text(attributes.fetch(:idempotency_key), :stable_attempt_key)
            @metadata = immutable_metadata(attributes.fetch(:metadata))
            validate_pairs!
            freeze
          end

          private

          def uuid(value)
            Domain::UuidReference.new(value)
          end

          def optional_uuid(value)
            value.nil? ? nil : uuid(value)
          end

          def text(value, name)
            raise ArgumentError, "#{name} must be nonblank" unless value.is_a?(String) && !value.empty?

            value.dup.freeze
          end

          def optional_text(value, name)
            value.nil? ? nil : text(value, name)
          end

          def timestamp(value, name)
            value = value.to_time.utc if value.respond_to?(:to_time)
            raise ArgumentError, "#{name} must be a UTC Time" unless value.instance_of?(Time) && value.utc?

            value.dup.freeze
          end

          def immutable_metadata(value)
            raise ArgumentError, "metadata must be a Hash" unless value.instance_of?(Hash)

            value.to_h do |key, item|
              frozen_item = item.is_a?(String) ? item.dup.freeze : item
              [ key.to_s.dup.freeze, frozen_item ]
            end.freeze
          end

          def validate_pairs!
            raise ArgumentError, "target evidence is incomplete" unless target_type.nil? == target_id.nil?
            raise ArgumentError, "event_version must be positive" unless event_version.is_a?(Integer) && event_version.positive?
          end
        end
      end
    end
  end
end
