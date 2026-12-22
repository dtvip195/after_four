module Identity
  module Application
    module Contracts
      class CredentialAuthenticationResult
        attr_reader :issued_session, :failure_code

        def self.success(issued_session)
          new(issued_session:, failure_code: nil)
        end

        def self.failure(failure_code)
          new(issued_session: nil, failure_code:)
        end

        def initialize(issued_session:, failure_code:)
          @issued_session = issued_session
          @failure_code = failure_code
          freeze
        end
      end
    end
  end
end
