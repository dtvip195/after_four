module BrandManagement
  module Application
    module Contracts
      class OwnerBrandManagementResult
        attr_reader :payload, :error_code

        def self.success(payload = {})
          new(payload: payload.freeze)
        end

        def self.failure(error_code)
          new(error_code:)
        end

        def initialize(payload: {}, error_code: nil)
          @payload = payload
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
