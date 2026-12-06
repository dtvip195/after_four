module Identity
  module Application
    module Contracts
      class PrivilegedAuthenticationResult
        attr_reader :status, :payload, :error_code

        def self.success(payload = {})
          new(status: :success, payload: payload.freeze)
        end

        def self.failure(error_code = "authentication_failed")
          new(status: :failure, error_code: error_code)
        end

        def initialize(status:, payload: {}, error_code: nil)
          @status = status
          @payload = payload.freeze
          @error_code = error_code
          freeze
        end

        def success?
          status == :success
        end
      end
    end
  end
end
