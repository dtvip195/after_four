module Platform
  module Administration
    module Application
      class ConsoleResult
        attr_reader :status, :data, :error_code

        def self.success(data = {})
          new(status: :success, data: data)
        end

        def self.failure(error_code)
          new(status: :failure, error_code: error_code)
        end

        def initialize(status:, data: {}, error_code: nil)
          @status = status
          @data = data.freeze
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
