module Api
  module V1
    class BaseController < ApplicationController
      include ApiErrorRendering

      private

      def render_api_success(data:, meta: {}, status: :ok)
        render json: {
          data: data,
          meta: { request_id: request.request_id }.merge(meta)
        }, status: status
      end
    end
  end
end
