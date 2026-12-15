module Identity
  module Application
    module UseCases
      class SignIn
        Result = Data.define(:issued_session)

        def initialize(credential_authenticator:)
          @credential_authenticator = credential_authenticator
        end

        def call(brand_id:, username:, password:)
          issued_session = credential_authenticator.call(
            brand_identifier: brand_id,
            username: username,
            password: password
          )
          Result.new(issued_session: issued_session)
        end

        private

        attr_reader :credential_authenticator
      end
    end
  end
end
