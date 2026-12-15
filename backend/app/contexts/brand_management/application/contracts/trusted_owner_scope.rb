module BrandManagement
  module Application
    module Contracts
      class TrustedOwnerScope
        UUID_PATTERN = /\A[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}\z/
        ISSUANCE_MARKER = Object.new.freeze
        private_constant :ISSUANCE_MARKER

        attr_reader :owner_identity_id, :brand_id

        def self.trusted?(value)
          value.instance_of?(self) && value.frozen? && value.__send__(:issued_with?, ISSUANCE_MARKER)
        end

        def initialize(owner_identity_id:, brand_id:, issuance_marker:)
          raise ArgumentError, "untrusted Owner scope" unless issuance_marker.equal?(ISSUANCE_MARKER)
          unless [ owner_identity_id, brand_id ].all? { |value| UUID_PATTERN.match?(value.to_s) }
            raise ArgumentError, "Owner scope identifiers must be canonical UUIDs"
          end

          @owner_identity_id = owner_identity_id.dup.freeze
          @brand_id = brand_id.dup.freeze
          @issuance_marker = issuance_marker
          freeze
        end

        class << self
          private

          def issue(owner_identity_id:, brand_id:)
            new(owner_identity_id:, brand_id:, issuance_marker: ISSUANCE_MARKER)
          end

          private :new
        end

        private

        def issued_with?(marker)
          @issuance_marker.equal?(marker)
        end
      end
    end
  end
end
