module Inventory
  module Application
    module Ports
      class Repository
        class NotFound < StandardError; end
        class Conflict < StandardError; end
        class Stale < StandardError
          attr_reader :current_version

          def initialize(current_version)
            @current_version = current_version
            super("Inventory record is stale")
          end
        end

        def dashboard(**) = raise NotImplementedError
        def cost_report(**) = raise NotImplementedError
        def consumption_sales_facts(**) = raise NotImplementedError
        def create_material(**) = raise NotImplementedError
        def create_supplier(**) = raise NotImplementedError
        def create_recipe(**) = raise NotImplementedError
        def transition_recipe(**) = raise NotImplementedError
        def receive_goods(**) = raise NotImplementedError
        def create_stocktake(**) = raise NotImplementedError
        def post_stocktake(**) = raise NotImplementedError
        def record_waste(**) = raise NotImplementedError
        def consume_preparation_item(**) = raise NotImplementedError
      end
    end
  end
end
