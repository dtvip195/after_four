module Orders
  module Application
    module Errors
      class InvalidDraft < StandardError
        attr_reader :attributes

        def initialize(attributes:, message: "Thông tin đơn hàng nháp không hợp lệ")
          @attributes = attributes.freeze
          super(message)
        end
      end
    end
  end
end
