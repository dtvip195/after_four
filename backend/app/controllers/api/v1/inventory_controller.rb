module Api
  module V1
    class InventoryController < BaseController
      include IdentitySessionAuthentication
      include PosBusinessAuthorization

      before_action :authenticate_identity_session!
      before_action :require_same_origin!, except: %i[index cost_report]
      before_action :verify_identity_csrf!, except: %i[index cost_report]

      rescue_from Inventory::Domain::Errors::RuleViolation, with: :render_rule_violation
      rescue_from Inventory::Application::Ports::Repository::NotFound,
        with: :render_resource_not_found
      rescue_from Inventory::Application::Ports::Repository::Conflict, with: :render_conflict
      rescue_from Inventory::Application::Ports::Repository::Stale, with: :render_stale

      def index
        authorization = inventory_authorization(:read)
        return unless authorization

        result = service.dashboard(
          authorization: authorization,
          from: params[:from],
          to: params[:to],
          movement_cursor: params[:movement_cursor],
          movement_limit: params[:movement_limit]
        )
        render_api_success(data: InventoryPresenter.workspace(params[:branch_id], result.data))
      end

      def cost_report
        authorization = inventory_authorization(:cost_read)
        return unless authorization

        result = service.cost_report(authorization: authorization, from: params[:from], to: params[:to])
        render_api_success(data: InventoryPresenter.cost_report(params[:branch_id], result.data))
      end

      def create_material
        execute_create(:manage, :create_material, "inventory_material", material_data)
      end

      def create_supplier
        execute_create(:manage, :create_supplier, "inventory_supplier", supplier_data)
      end

      def create_recipe
        execute_create(:manage, :create_recipe, "inventory_recipe_version", recipe_data)
      end

      def submit_recipe
        transition_recipe(:submit, :manage)
      end

      def approve_recipe
        transition_recipe(:approve, :approve)
      end

      def activate_recipe
        transition_recipe(:activate, :approve)
      end

      def receive_goods
        execute_create(:record, :receive_goods, "inventory_goods_receipt", receipt_data)
      end

      def create_stocktake
        execute_create(:record, :create_stocktake, "inventory_stocktake", stocktake_data)
      end

      def post_stocktake
        data = exact_data!(%w[reason])
        intent = action_intent(
          resource_type: "inventory_stocktake",
          resource_reference: params[:id],
          decision: "post",
          attributes: { "reason" => data.fetch("reason") }
        )
        authorization = inventory_authorization(:approve, action_intent: intent)
        return unless authorization

        result = service.post_stocktake(
          authorization: authorization,
          stocktake_id: params[:id],
          reason: data.fetch("reason"),
          expected_version: expected_version,
          idempotency_key: idempotency_key
        )
        render_command(result, "inventory_stocktake")
      end

      def record_waste
        execute_create(:record, :record_waste, "inventory_waste_event", waste_data)
      end

      private

      def service = InventoryComposition.operations

      def execute_create(operation, method, type, attributes)
        authorization = inventory_authorization(operation)
        return unless authorization

        result = service.public_send(
          method,
          authorization: authorization,
          attributes: attributes,
          idempotency_key: idempotency_key
        )
        render_command(result, type)
      end

      def transition_recipe(transition, operation)
        data = transition == :activate ? exact_data!(%w[effective_at]) : exact_data!([])
        intent = if operation == :approve
          action_intent(
            resource_type: "inventory_recipe_version",
            resource_reference: params[:id],
            decision: transition.to_s,
            attributes: data
          )
        end
        authorization = inventory_authorization(operation, action_intent: intent)
        return unless authorization

        result = service.transition_recipe(
          authorization: authorization,
          recipe_id: params[:id],
          transition: transition,
          expected_version: expected_version,
          effective_at: data["effective_at"],
          idempotency_key: idempotency_key
        )
        render_command(result, "inventory_recipe_version")
      end

      def inventory_authorization(operation, action_intent: nil)
        branch = Identity::Application::Contracts::IdentityBranchReference.new(params[:branch_id])
        capability = InventoryAuthorizationAdapter::CAPABILITIES.fetch(operation)
        return unless authorize_pos_business!(
          capability: capability,
          branch_reference: branch,
          resource_branch_reference: branch,
          action_intent: action_intent
        )

        InventoryAuthorizationAdapter.new.call(
          identity_authorization: current_business_authorization,
          operation: operation
        )
      rescue ArgumentError, KeyError
        render_resource_not_found
        nil
      end

      def action_intent(resource_type:, resource_reference:, decision:, attributes:)
        Identity::Application::Contracts::BusinessActionIntent.new(
          resource_type: resource_type,
          resource_reference: resource_reference,
          approval_decision: decision,
          attributes: attributes
        )
      end

      def material_data
        exact_data!(%w[code name material_kind category base_unit purchase_unit
          purchase_to_base_factor provenance_classification provenance_reference], optional: %w[
          catalog_variant_id active perishable lot_tracking_required shelf_life_days storage_notes])
      end

      def supplier_data
        exact_data!(%w[code name provenance_classification], optional: %w[document_reference active])
      end

      def recipe_data
        exact_data!(%w[catalog_variant_id yield_quantity yield_unit servings_yield
          evidence_reference components])
      end

      def receipt_data
        exact_data!(%w[supplier_id lines], optional: %w[supplier_document_reference received_at])
      end

      def stocktake_data
        exact_data!(%w[lines])
      end

      def waste_data
        exact_data!(%w[material_id quantity unit reason_code explanation], optional: %w[
          related_preparation_item_id related_stocktake_id occurred_at])
      end

      def exact_data!(required, optional: [])
        data = request.request_parameters.fetch("data")
        hash = data.respond_to?(:to_unsafe_h) ? data.to_unsafe_h : data
        unless hash.is_a?(Hash) && (required - hash.keys).empty? &&
            (hash.keys - required - optional).empty?
          raise invalid_request
        end
        hash
      rescue KeyError
        raise invalid_request
      end

      def idempotency_key = request.headers["Idempotency-Key"]

      def expected_version
        match = request.headers["If-Match"]&.match(/\A"v(0|[1-9]\d*)"\z/)
        raise invalid_request unless match

        match[1].to_i
      end

      def render_command(result, type)
        data = result.data
        response.set_header("ETag", %Q("v#{data[:version]}")) if data.key?(:version)
        response.set_header("Idempotent-Replayed", result.replayed.to_s)
        render_api_success(
          data: InventoryPresenter.resource(type, data),
          status: result.replayed ? :ok : :created
        )
      end

      def invalid_request
        Inventory::Domain::Errors::RuleViolation.new(
          "invalid_request", "Yêu cầu kho không hợp lệ."
        )
      end

      def render_rule_violation(error)
        status = case error.code
        when "resource_not_found" then :not_found
        when "forbidden" then :forbidden
        when "invalid_request", "invalid_decimal", "invalid_quantity", "invalid_unit",
          "incompatible_unit", "invalid_conversion_factor" then :unprocessable_content
        when "service_unavailable" then :service_unavailable
        else :conflict
        end
        render_api_error(
          code: error.code,
          message: error.message,
          status: status,
          details: error.details,
          retryable: %w[concurrent_modification service_unavailable].include?(error.code)
        )
      end

      def render_conflict(error)
        render_api_error(code: "conflict", message: error.message, status: :conflict)
      end

      def render_stale(error)
        render_api_error(
          code: "concurrent_modification",
          message: "Dữ liệu kho đã thay đổi. Hãy tải lại.",
          status: :conflict,
          details: { current_version: error.current_version },
          retryable: true
        )
      end
    end
  end
end
