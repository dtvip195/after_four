require "rails_helper"

RSpec.describe "API error responses", type: :request do
  it "returns the canonical error envelope and correlation ID for an unknown v1 route" do
    get "/api/v1/does-not-exist", headers: { "X-Request-ID" => "req-error-test" }

    expect(response).to have_http_status(:not_found)
    expect(response.headers["X-Request-ID"]).to eq("req-error-test")
    expect(response.parsed_body).to eq(
      "error" => {
        "code" => "resource_not_found",
        "message" => "Dữ liệu không tồn tại hoặc không còn khả dụng.",
        "request_id" => "req-error-test",
        "retryable" => false,
        "details" => {},
        "field_errors" => []
      }
    )
  end

  it "replaces an unexpected English presentation message with the safe Vietnamese fallback" do
    controller = Api::V1::ErrorsController
    allow(Rails.application.config).to receive(:consider_all_requests_local).and_return(false)
    allow_any_instance_of(controller).to receive(:not_found).and_raise(StandardError, "SQL connection failed")

    get "/api/v1/does-not-exist", headers: { "X-Request-ID" => "req-safe-message" }

    expect(response).to have_http_status(:internal_server_error)
    expect(response.parsed_body.dig("error", "message"))
      .to eq("Đã xảy ra lỗi trong quá trình xử lý. Vui lòng thử lại sau.")
    expect(response.body).not_to include("SQL connection failed", "StandardError")
  end
end
