module Api
  module V1
    class BaseController < ApplicationController
      include ApiErrorRendering
      rescue_from StandardError, with: :render_unexpected_error

      private

      def render_api_success(data:, meta: {}, status: :ok)
        render json: {
          data: data,
          meta: { request_id: request.request_id }.merge(meta)
        }, status: status
      end

      def render_unexpected_error(error)
        raise error if Rails.application.config.consider_all_requests_local

        Rails.logger.error(
          event: "api_unexpected_error",
          request_id: request.request_id,
          error_class: error.class.name,
          error_message: error.message
        )
        render_api_error(
          code: "unknown_error",
          message: nil,
          status: :internal_server_error
        )
      end
    end
  end
end
