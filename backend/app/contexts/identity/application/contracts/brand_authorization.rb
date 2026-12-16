module Identity
  module Application
    module Contracts
      class BrandAuthorization
        ISSUANCE_MARKER = Object.new.freeze
        private_constant :ISSUANCE_MARKER

        attr_reader :user_id, :session_id, :brand_id, :capability,
          :membership_id, :evaluated_at, :assurance_reference,
          :correlation_reference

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

        def initialize(
          user_id:,
          session_id:,
          brand_id:,
          capability:,
          membership_id:,
          evaluated_at:,
          assurance_reference:,
          correlation_reference:,
          issuance_marker:
        )
          raise ArgumentError, "untrusted brand authorization" unless issuance_marker.equal?(ISSUANCE_MARKER)

          @user_id = user_id.dup.freeze
          @session_id = session_id.dup.freeze
          @brand_id = brand_id.dup.freeze
          @capability = capability
          @membership_id = membership_id.dup.freeze
          @evaluated_at = evaluated_at.dup.utc.freeze
          @assurance_reference = assurance_reference
          @correlation_reference = correlation_reference
          @issuance_marker = issuance_marker
          freeze
        end

        def issued_with?(marker)
          @issuance_marker.equal?(marker)
        end

        def initialize_copy(_source)
          raise TypeError, "BrandAuthorization cannot be copied"
        end
      end
    end
  end
end
