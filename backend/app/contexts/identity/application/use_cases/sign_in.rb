module Identity
  module Application
    module UseCases
      class SignIn
        Result = Data.define(:issued_session, :failure_code)

        def initialize(credential_authenticator:)
          @credential_authenticator = credential_authenticator
        end

        def call(brand_id:, username:, password:)
          authentication = credential_authenticator.call(
            brand_identifier: brand_id,
            username: username,
            password: password
          )
          Result.new(
            issued_session: authentication.issued_session,
            failure_code: authentication.failure_code
          )
        end

        private

        attr_reader :credential_authenticator
      end
    end
  end
end
