module Api
  module V1
    class InventoryPresenter
      class << self
        def workspace(branch_id, attributes)
          { type: "inventory_workspace", id: branch_id, attributes: attributes }
        end

        def cost_report(branch_id, attributes)
          { type: "inventory_cost_report", id: branch_id, attributes: attributes }
        end

        def resource(type, attributes)
          id = attributes.fetch(:id)
          { type: type, id: id, attributes: attributes.except(:id) }
        end
      end
    end
  end
end
