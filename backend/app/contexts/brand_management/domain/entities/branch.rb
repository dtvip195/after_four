module BrandManagement
  module Domain
    module Entities
      class Branch
        attr_reader :id, :brand_id, :name, :timezone_name, :status

        def initialize(id:, brand_id:, name:, timezone_name:, status:)
          @id = String(id).freeze
          @brand_id = String(brand_id).freeze
          @name = String(name).freeze
          @timezone_name = String(timezone_name).freeze
          @status = String(status).freeze
          freeze
        end

        def active?
          status == "active"
        end
      end
    end
  end
end
