module Catalog
  module Application
    module Contracts
      class BranchAvailabilityAuthorization
        UUID_PATTERN = /\A[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}\z/
        ISSUANCE_MARKER = Object.new.freeze
        private_constant :ISSUANCE_MARKER

        attr_reader :organization_id, :branch_id, :actor_id

        def self.trusted?(value)
          value.instance_of?(self) && value.frozen? && value.__send__(:issued_with?, ISSUANCE_MARKER)
        end

        class << self
          private

          def issue(**attributes)
            new(**attributes, issuance_marker: ISSUANCE_MARKER)
          end

          private :new
        end

        private

        def initialize(organization_id:, branch_id:, actor_id:, issuance_marker:)
          raise ArgumentError, "untrusted Branch availability authorization" unless issuance_marker.equal?(ISSUANCE_MARKER)

          identifiers = [ organization_id, branch_id, actor_id ]
          unless identifiers.all? { |value| value.is_a?(String) && value.match?(UUID_PATTERN) }
            raise ArgumentError, "Branch availability authorization identifiers must be canonical UUIDs"
          end

          @organization_id = organization_id.dup.freeze
          @branch_id = branch_id.dup.freeze
          @actor_id = actor_id.dup.freeze
          @issuance_marker = issuance_marker
          freeze
        end

        def issued_with?(marker) = @issuance_marker.equal?(marker)

        def initialize_copy(_source)
          raise TypeError, "BranchAvailabilityAuthorization cannot be copied"
        end
      end
    end
  end
end
