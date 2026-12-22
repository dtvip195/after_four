module Identity
  module Application
    module Contracts
      class IdentityBrandAuthenticationReference
        attr_reader :value, :status

        def initialize(value, status:)
          raise ArgumentError, "value must be a canonical UUID" unless IdentityBrandReference.valid_value?(value)

          @value = value.dup.freeze
          @status = status.to_s.dup.freeze
          freeze
        end
      end
    end
  end
end
