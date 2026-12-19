require "securerandom"

module Api
  module V1
    class PlatformRootE2eController < ActionController::API
      before_action :require_disposable_loopback

      def device_proof
        input = params.permit(:method, :path, :device_identity)
        method = input[:method].to_s.upcase
        path = input[:path].to_s
        device_identity = input[:device_identity].to_s
        unless method.match?(/\A[A-Z]+\z/) && path.start_with?("/api/v1/platform/") &&
            device_identity.match?(Identity::Infrastructure::Security::PlatformRootManagedDeviceIngress::DEVICE_PATTERN)
          return render json: { error: "not_found" }, status: :not_found
        end

        timestamp = Time.current.to_i.to_s
        nonce = SecureRandom.urlsafe_base64(18)
        proof = Identity::Infrastructure::Security::PlatformRootManagedDeviceIngress.proof(
          signing_key: ENV.fetch("PLATFORM_ROOT_INGRESS_SIGNING_KEY"),
          method:, path:, device_identity:, timestamp:, nonce:
        )
        response.set_header("Cache-Control", "no-store")
        render json: { timestamp:, nonce:, proof:, plane: "private-root" }, status: :ok
      rescue KeyError
        render json: { error: "not_found" }, status: :not_found
      end

      private

      def require_disposable_loopback
        token = request.headers["X-After-Four-E2E-Token"].to_s
        configured = ENV["AFTER_FOUR_E2E_PROOF_TOKEN"].to_s
        return if Rails.env.test? && request.remote_ip == "127.0.0.1" && configured.present? &&
          ActiveSupport::SecurityUtils.secure_compare(token, configured)

        render json: { error: "not_found" }, status: :not_found
      end
    end
  end
end
