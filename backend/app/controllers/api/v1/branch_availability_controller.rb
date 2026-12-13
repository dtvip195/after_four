module Api
  module V1
    class BranchAvailabilityController < BaseController
      include IdentitySessionAuthentication
      include PosBusinessAuthorization

      before_action :authenticate_identity_session!
      before_action :require_same_origin!, only: :change
      before_action :verify_identity_csrf!, only: :change

      def index
        branch = authorize_branch(Identity::Domain::ValueObjects::PosCapability::CATALOG_AVAILABILITY_READ)
        return unless branch

        snapshots = FrontlineOperationsComposition.availability_repository.list(
          organization_id: current_business_authorization.organization_id,
          branch_id: branch.value
        )
        render_api_success(data: snapshots.map { |snapshot| BranchAvailabilityPresenter.render(snapshot) })
      end

      def change
        branch = authorize_branch(Identity::Domain::ValueObjects::PosCapability::CATALOG_AVAILABILITY_MANAGE)
        return unless branch

        data = params[:data]
        unless data.is_a?(ActionController::Parameters) &&
            (data.keys - %w[available reason expected_restored_at]).empty? && data.key?(:available)
          return render_invalid_request
        end
        result = FrontlineOperationsComposition.change_branch_availability(
          business_authorization: current_business_authorization,
          session_secret: identity_session_database_secret,
          variant_id: params[:variant_id],
          available: data[:available],
          reason: data[:reason],
          expected_restored_at: data[:expected_restored_at],
          expected_version: expected_version,
          idempotency_key: idempotency_key
        )
        response.set_header("ETag", %Q("v#{result.snapshot.version}"))
        response.set_header("Idempotent-Replayed", result.replayed.to_s)
        render_api_success(data: BranchAvailabilityPresenter.render(result.snapshot))
      rescue Catalog::Application::Ports::BranchAvailabilityRepository::NotFound
        render_resource_not_found
      rescue Catalog::Application::Ports::BranchAvailabilityRepository::Stale => error
        render_api_error(
          code: "concurrent_modification",
          message: "Trạng thái bán hàng đã thay đổi. Hãy tải lại.",
          status: :conflict,
          details: { current_version: error.current_version }
        )
      rescue ArgumentError
        render_invalid_request
      end

      private

      def authorize_branch(capability)
        branch = Identity::Application::Contracts::IdentityBranchReference.new(params[:branch_id])
        return branch if authorize_pos_business!(
          capability: capability,
          branch_reference: branch,
          resource_branch_reference: branch
        )

        nil
      rescue ArgumentError
        render_resource_not_found
        nil
      end

      def expected_version
        match = request.headers["If-Match"]&.match(/\A"v(0|[1-9]\d*)"\z/)
        raise ArgumentError unless match

        match[1].to_i
      end

      def idempotency_key
        value = request.headers["Idempotency-Key"]
        raise ArgumentError unless value.is_a?(String) && value.length.between?(16, 200)

        value
      end

      def render_invalid_request
        render_api_error(
          code: "invalid_request",
          message: "Yêu cầu thay đổi trạng thái bán không hợp lệ.",
          status: :unprocessable_content
        )
      end
    end
  end
end
