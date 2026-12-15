module AccessControl
  module Application
    module Contracts
      class PermissionSettingsResult
        attr_reader :payload, :error_code

        def self.success(payload = {})
          new(payload:, error_code: nil)
        end

        def self.failure(error_code)
          new(payload: {}, error_code:)
        end

        def initialize(payload:, error_code:)
          @payload = payload.freeze
          @error_code = error_code
          freeze
        end

        def success?
          error_code.nil?
        end
      end
    end
  end
end
