module Platform
  module AuditEvidence
    module Domain
      class Registration
        MACHINE_IDENTIFIER = /\A[a-z][a-z0-9]*(?:[._-][a-z0-9]+)*\z/

        attr_reader :registration_id, :failure_class, :producer_key, :event_type, :event_version

        def initialize(registration_id:, failure_class:, producer_key:, event_type:, event_version:)
          @registration_id = UuidReference.new(registration_id)
          @failure_class = machine_identifier(failure_class, 40)
          @producer_key = machine_identifier(producer_key, 100)
          @event_type = machine_identifier(event_type, 160)
          raise ArgumentError, "event_version must be positive" unless event_version.is_a?(Integer) && event_version.positive?

          @event_version = event_version
          freeze
        end

        private

        def machine_identifier(value, maximum_length)
          unless value.is_a?(String) && value.length <= maximum_length && value.match?(MACHINE_IDENTIFIER)
            raise ArgumentError, "invalid machine identifier"
          end

          value.dup.freeze
        end
      end
    end
  end
end
