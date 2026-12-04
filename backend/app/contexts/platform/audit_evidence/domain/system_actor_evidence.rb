module Platform
  module AuditEvidence
    module Domain
      class SystemActorEvidence
        attr_reader :producer_key, :producer_version, :invocation_id

        def initialize(producer_key:, producer_version:, invocation_id:)
          unless producer_key.is_a?(String) && producer_key.length <= 120 &&
              producer_key.match?(Registration::MACHINE_IDENTIFIER)
            raise ArgumentError, "invalid system producer key"
          end
          unless producer_version.is_a?(Integer) && producer_version.positive?
            raise ArgumentError, "invalid system producer version"
          end

          @producer_key = producer_key.dup.freeze
          @producer_version = producer_version
          @invocation_id = UuidReference.new(invocation_id)
          freeze
        end
      end
    end
  end
end
