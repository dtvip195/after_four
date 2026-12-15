module BrandManagement
  module Domain
    module Entities
      class Brand
        attr_reader :id, :name, :slug, :status

        def initialize(id:, name:, slug:, status:)
          @id = String(id).freeze
          @name = String(name).freeze
          @slug = String(slug).freeze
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
