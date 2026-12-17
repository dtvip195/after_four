module Api
  module V1
    class PrintJobsController < BaseController
      include IdentitySessionAuthentication
      include PosBusinessAuthorization

      EVENT_BY_ACTION = {
        "submit" => "submitted_to_browser",
        "confirm" => "operator_confirmed",
        "fail" => "failed",
        "unknown" => "unknown",
        "fallback" => "fallback_used"
      }.freeze

      before_action :authenticate_identity_session!
      before_action :require_same_origin!, except: :index
      before_action :verify_identity_csrf!, except: :index

      rescue_from Operations::Application::Ports::PrintJobRepository::NotFound,
        with: :render_resource_not_found
      rescue_from Operations::Application::Ports::PrintableDocumentSource::NotFound,
        with: :render_resource_not_found

      def index
        branch = authorize_branch(Identity::Domain::ValueObjects::PosCapability::PRINT_JOBS_READ)
        return unless branch

        snapshots = FrontlineOperationsComposition.visible_print_jobs(
          brand_id: current_business_authorization.brand_id,
          branch_id: branch.value,
          read_scope: current_order_read_scope,
          limit: 50
        )
        render_api_success(data: snapshots.map { |snapshot| PrintJobPresenter.render(snapshot) })
      end

      def create
        branch = authorize_branch(Identity::Domain::ValueObjects::PosCapability::PRINT_JOBS_EXECUTE)
        return unless branch
        data = allowed_data(
          allowed: %w[source_kind source_id original_print_job_id reprint_reason],
          required: %w[source_kind source_id]
        )
        return unless data

        result = FrontlineOperationsComposition.create_print_job_use_case.call(
          brand_id: current_business_authorization.brand_id,
          branch_id: branch.value,
          source_kind: data.fetch("source_kind"),
          source_id: data.fetch("source_id"),
          actor_id: current_business_authorization.user_id,
          idempotency_key: idempotency_key,
          read_scope: current_order_read_scope,
          original_print_job_id: data["original_print_job_id"],
          reprint_reason: data["reprint_reason"]
        )
        render_result(result, status: result.replayed ? :ok : :created)
      rescue Operations::Application::Ports::PrintableDocumentSource::NotPrintable
        render_api_error(
          code: "document_not_printable",
          message: "Chứng từ chưa đủ điều kiện để in.",
          status: :conflict
        )
      rescue ArgumentError
        render_invalid_request
      end

      def submit = record_event("submit")
      def confirm = record_event("confirm")
      def fail = record_event("fail")
      def unknown = record_event("unknown")
      def fallback = record_event("fallback")

      private

      def record_event(action)
        branch = authorize_branch(Identity::Domain::ValueObjects::PosCapability::PRINT_JOBS_EXECUTE)
        return unless branch
        event_type = EVENT_BY_ACTION.fetch(action)
        needs_reason = %w[failed unknown fallback_used].include?(event_type)
        data = allowed_data(allowed: %w[reason], required: needs_reason ? %w[reason] : [])
        return unless data
        existing = FrontlineOperationsComposition.print_job_repository.find(
          brand_id: current_business_authorization.brand_id,
          branch_id: branch.value,
          id: params[:id]
        )
        unless existing && FrontlineOperationsComposition.source_visible?(
          source_kind: existing.source_kind,
          source_id: existing.source_id,
          branch_id: branch.value,
          read_scope: current_order_read_scope
        )
          return render_resource_not_found
        end

        result = FrontlineOperationsComposition.record_print_event_use_case.call(
          brand_id: current_business_authorization.brand_id,
          branch_id: branch.value,
          job_id: params[:id],
          event_type: event_type,
          actor_id: current_business_authorization.user_id,
          reason: data["reason"],
          expected_version: expected_version,
          idempotency_key: idempotency_key
        )
        render_result(result)
      rescue Operations::Application::Ports::PrintJobRepository::Stale => error
        render_api_error(
          code: "concurrent_modification",
          message: "Trạng thái lần in đã thay đổi. Hãy tải lại.",
          status: :conflict,
          details: { current_version: error.current_version }
        )
      rescue Operations::Domain::Errors::RuleViolation => error
        render_api_error(code: error.code, message: error.message, status: :conflict, details: error.details)
      rescue ArgumentError, TypeError
        render_invalid_request
      end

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

      def allowed_data(allowed:, required:)
        value = params[:data]
        value = ActionController::Parameters.new if value.nil? && required.empty?
        unless value.is_a?(ActionController::Parameters) && (value.keys - allowed).empty? &&
            required.all? { |key| value[key].is_a?(String) && value[key].present? }
          render_invalid_request
          return nil
        end
        value.to_unsafe_h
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
        render_api_success(data: PrintJobPresenter.render(result.snapshot), status: status)
      end

      def render_invalid_request
        render_api_error(
          code: "invalid_request",
          message: "Yêu cầu in không hợp lệ.",
          status: :unprocessable_content
        )
      end
    end
  end
end
