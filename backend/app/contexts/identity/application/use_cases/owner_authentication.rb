module Identity
  module Application
    module UseCases
      class OwnerAuthentication
        OPERATIONS = %i[
          authentication_verify authenticate_session verify_csrf sign_out
          step_up_options step_up_verify assurance_valid owner_profile
        ].freeze

        def initialize(adapter:)
          @adapter = adapter
        end

        def call(operation:, **input)
          raise ArgumentError, "unsupported Owner authentication operation" unless OPERATIONS.include?(operation)

          adapter.call(operation:, input: input.freeze)
        rescue ArgumentError, KeyError, TypeError
          Contracts::PrivilegedAuthenticationResult.failure
        end

        private

        attr_reader :adapter
      end
    end
  end
end
