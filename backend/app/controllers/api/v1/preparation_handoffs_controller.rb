module Api
  module V1
    class PreparationHandoffsController < BaseController
      include IdentitySessionAuthentication
      include PosBusinessAuthorization

      before_action :authenticate_identity_session!
      before_action :require_same_origin!, except: :index
      before_action :verify_identity_csrf!, except: :index

      rescue_from Preparation::Application::Ports::HandoffRepository::NotFound,
        with: :render_resource_not_found

      def index
        branch = authorize_branch(Identity::Domain::ValueObjects::PosCapability::PREPARATION_HANDOFF_READ)
        return unless branch

        snapshots = FrontlineOperationsComposition.handoff_repository.list(
          brand_id: current_business_authorization.brand_id,
          branch_id: branch.value,
          visibility_scope: preparation_order_visibility_scope
        )
        render_api_success(
          data: snapshots.map { |snapshot| PreparationHandoffPresenter.render(snapshot) }
        )
      end

      def mark_ready
        branch = authorize_branch(Identity::Domain::ValueObjects::PosCapability::PREPARATION_HANDOFF_EXECUTE)
        return unless branch
        return unless visible_ticket?(branch, params[:ticket_id])
        ensure_empty_data!

        result = FrontlineOperationsComposition.mark_handoff_ready_use_case.call(
          brand_id: current_business_authorization.brand_id,
          branch_id: branch.value,
          ticket_id: params[:ticket_id],
          actor_id: current_business_authorization.user_id,
          idempotency_key: idempotency_key
        )
        render_result(result, status: result.replayed ? :ok : :created)
      rescue ArgumentError
        render_invalid_request
      end

      def hand_over
        branch = authorize_branch(Identity::Domain::ValueObjects::PosCapability::PREPARATION_HANDOFF_EXECUTE)
        return unless branch
        return unless visible_handoff?(branch, params[:handoff_id])
        data = exact_data(%w[linkage_basis confirmation_method])
        return unless data

        result = FrontlineOperationsComposition.complete_handoff_use_case.call(
          brand_id: current_business_authorization.brand_id,
          branch_id: branch.value,
          handoff_id: params[:handoff_id],
          actor_id: current_business_authorization.user_id,
          linkage_basis: data.fetch("linkage_basis"),
          confirmation_method: data.fetch("confirmation_method"),
          expected_version: expected_version,
          idempotency_key: idempotency_key
        )
        render_result(result)
      rescue Preparation::Application::Ports::HandoffRepository::Stale => error
        render_api_error(
          code: "concurrent_modification",
          message: "Trạng thái bàn giao đã thay đổi. Hãy tải lại.",
          status: :conflict,
          details: { current_version: error.current_version }
        )
      rescue Preparation::Domain::Errors::RuleViolation => error
        render_api_error(code: error.code, message: error.message, status: :conflict, details: error.details)
      rescue ArgumentError, TypeError
        render_invalid_request
      end

      def report_issue
        branch = authorize_branch(Identity::Domain::ValueObjects::PosCapability::PREPARATION_HANDOFF_EXECUTE)
        return unless branch
        return unless visible_handoff?(branch, params[:handoff_id])
        data = exact_data(%w[reason])
        return unless data

        result = FrontlineOperationsComposition.report_handoff_issue_use_case.call(
          brand_id: current_business_authorization.brand_id,
          branch_id: branch.value,
          handoff_id: params[:handoff_id],
          actor_id: current_business_authorization.user_id,
          reason: data.fetch("reason"),
          idempotency_key: idempotency_key
        )
        render_result(result)
      rescue ArgumentError
        render_invalid_request
      end

      private

      def authorize_branch(capability)
        branch = Identity::Application::Contracts::IdentityBranchReference.new(params[:branch_id])
        return branch if authorize_pos_business!(
          capability: capability,
          branch_reference: branch,
          resource_branch_reference: branch,
          require_order_read_scope: true
        )

        nil
      rescue ArgumentError
        render_resource_not_found
        nil
      end

      def preparation_order_visibility_scope
        PreparationOrderVisibilityScopeAdapter.new.call(read_scope: current_order_read_scope)
      end

      def visible_ticket?(branch, ticket_id)
        result = PreparationComposition.preparation_ticket_query.call(
          branch_reference: Preparation::Application::Contracts::BranchReference.new(branch.value),
          ticket_reference: Preparation::Application::Contracts::PreparationTicketReference.new(ticket_id),
          visibility_scope: preparation_order_visibility_scope
        )
        return true if result.found?

        render_resource_not_found
        false
      rescue ArgumentError
        render_resource_not_found
        false
      end

      def visible_handoff?(branch, handoff_id)
        FrontlineOperationsComposition.handoff_repository.find(
          brand_id: current_business_authorization.brand_id,
          branch_id: branch.value,
          handoff_id:,
          visibility_scope: preparation_order_visibility_scope
        )
        true
      rescue Preparation::Application::Ports::HandoffRepository::NotFound, ArgumentError
        render_resource_not_found
        false
      end

      def exact_data(keys)
        value = params[:data]
        unless value.is_a?(ActionController::Parameters) && value.keys.sort == keys.sort &&
            keys.all? { |key| value[key].is_a?(String) && value[key].present? }
          render_invalid_request
          return nil
        end
        value.to_unsafe_h
      end

      def ensure_empty_data!
        value = params[:data]
        raise ArgumentError unless value.nil? || value.empty?
      end

      def idempotency_key
        value = request.headers["Idempotency-Key"]
        raise ArgumentError unless value.is_a?(String) && value.length.between?(16, 200)

        value
      end

      def expected_version
        match = request.headers["If-Match"]&.match(/\A"v(0|[1-9]\d*)"\z/)
        raise ArgumentError unless match

        match[1].to_i
      end

      def render_result(result, status: :ok)
        response.set_header("ETag", %Q("v#{result.snapshot.version}"))
        response.set_header("Idempotent-Replayed", result.replayed.to_s)
        render_api_success(data: PreparationHandoffPresenter.render(result.snapshot), status: status)
      end

      def render_invalid_request
        render_api_error(
          code: "invalid_request",
          message: "Yêu cầu bàn giao không hợp lệ.",
          status: :unprocessable_content
        )
      end
    end
  end
end
