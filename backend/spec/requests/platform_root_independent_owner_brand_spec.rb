require "rails_helper"

RSpec.describe "Platform Root independent Owner and Brand provisioning", type: :request do
  include ActiveSupport::Testing::TimeHelpers

  let(:origin_headers) { { "Origin" => "http://localhost:5173" } }

  def totp(secret)
    ROTP::TOTP.new(
      secret,
      issuer: Identity::Infrastructure::Adapters::PinTotpPlatformRootAuthentication::TOTP_ISSUER,
      digits: 6,
      interval: 30
    ).at(Time.current)
  end

  def initialize_and_sign_in
    issued = PlatformRootIdentityComposition.authentication_use_case.call(
      operation: :issue_bootstrap,
      email: "root@example.test",
      display_name: "Platform Root"
    )
    post "/api/v1/platform/root/bootstrap/initialize",
      params: {
        token: issued.payload.fetch(:bootstrap_token),
        account_identifier: "after-four-root",
        pin: "86420975",
        pin_confirmation: "86420975"
      },
      headers: origin_headers,
      as: :json
    secret = response.parsed_body.fetch("manual_entry_key")
    post "/api/v1/platform/root/bootstrap/confirmation",
      params: {
        token: issued.payload.fetch(:bootstrap_token),
        totp_code: totp(secret),
        recovery_materials_acknowledged: true
      },
      headers: origin_headers,
      as: :json
    travel 30.seconds
    post "/api/v1/platform/root/authentication/verification",
      params: {
        account_identifier: "after-four-root",
        pin: "86420975",
        totp_code: totp(secret)
      },
      headers: origin_headers,
      as: :json
    expect(response).to have_http_status(:created), response.body
    @secret = secret
    @csrf = response.parsed_body.dig("session", "csrf_token")
  end

  def root_headers
    origin_headers.merge("X-Platform-CSRF-Token" => @csrf)
  end

  def step_up(action_code, target_id: nil)
    travel 30.seconds
    post "/api/v1/platform/root/step-up/verification",
      params: { action_code:, target_id:, totp_code: totp(@secret) },
      headers: root_headers,
      as: :json
    expect(response).to have_http_status(:ok), response.body
  end

  it "rejects unauthenticated Owner creation before accepting input" do
    expect do
      post "/api/v1/platform/administration/owners",
        params: {
          owner_id: "owner.unauthorized",
          owner_name: "Unauthorized Owner",
          password: "owner correct horse battery staple",
          password_confirmation: "owner correct horse battery staple"
        },
        headers: origin_headers,
        as: :json
    end.not_to change(Identity::Infrastructure::Persistence::OwnerIdentityRecord, :count)

    expect(response).to have_http_status(:unauthorized)
    expect(response.parsed_body.dig("error", "code")).to eq("authentication_required")
  end

  it "creates an unassigned Owner, creates an independent Brand, then assigns the existing Owner" do
    travel_to(Time.utc(2026, 12, 15, 4, 0, 0)) do
      initialize_and_sign_in

      step_up("platform.owner.create")
      post "/api/v1/platform/administration/owners",
        params: {
          owner_id: "owner.one",
          owner_name: "Owner One",
          password: "owner correct horse battery staple",
          password_confirmation: "owner correct horse battery staple"
        },
        headers: root_headers,
        as: :json
      expect(response).to have_http_status(:created), response.body
      owner_id = response.parsed_body.dig("data", "owner", "id")
      expect(Identity::Infrastructure::Persistence::OwnerBrandAssignmentRecord.count).to eq(0)

      step_up("platform.brand.create")
      post "/api/v1/platform/administration/brands",
        params: { name: "Independent Brand", slug: "independent-root-brand" },
        headers: root_headers,
        as: :json
      expect(response).to have_http_status(:created), response.body
      brand_id = response.parsed_body.dig("data", "brand", "id")
      brand = BrandManagement::Infrastructure::Persistence::BrandRecord.find(brand_id)
      expect(brand.organization_id).to be_nil
      ActiveRecord::Base.connection.execute(
        "SET CONSTRAINTS brands_validate_compatibility_anchor IMMEDIATE"
      )

      step_up("platform.owner.brand_assignment.create", target_id: brand_id)
      post "/api/v1/platform/administration/brands/#{brand_id}/owners",
        params: { owner_identity_id: owner_id },
        headers: root_headers,
        as: :json
      expect(response).to have_http_status(:created), response.body
      expect(Identity::Infrastructure::Persistence::OwnerBrandAssignmentRecord.last)
        .to have_attributes(owner_identity_id: owner_id, brand_id:, status: "active")

      post "/api/v1/owner/authentication/verification",
        params: {
          brand_id: "independent-root-brand",
          owner_id: "owner.one",
          password: "owner correct horse battery staple"
        },
        headers: origin_headers,
        as: :json
      expect(response).to have_http_status(:created), response.body
      expect(response.parsed_body.fetch("session")).to include(
        "owner_identity_id" => owner_id,
        "brand_id" => brand_id
      )
    end
  end

  it "requires a live Owner-create step-up before validating or persisting input" do
    travel_to(Time.utc(2026, 12, 15, 4, 30, 0)) do
      initialize_and_sign_in

      post "/api/v1/platform/root/step-up/verification",
        params: { action_code: "platform.owner.create", totp_code: "000000" },
        headers: root_headers,
        as: :json
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body.dig("error", "code")).to eq("totp_invalid")
      expect(response.parsed_body.dig("error", "message"))
        .to eq("Mã xác thực không chính xác. Vui lòng thử lại.")

      expect do
        post "/api/v1/platform/administration/owners",
          params: {
            owner_id: "owner.blocked",
            owner_name: "Blocked Owner",
            password: "owner correct horse battery staple",
            password_confirmation: "owner correct horse battery staple"
          },
          headers: root_headers,
          as: :json
      end.not_to change(Identity::Infrastructure::Persistence::OwnerIdentityRecord, :count)

      expect(response).to have_http_status(:forbidden)
      expect(response.parsed_body.dig("error", "code")).to eq("step_up_required")

      step_up("platform.owner.create")
      travel 5.minutes + 1.second

      expect do
        post "/api/v1/platform/administration/owners",
          params: {
            owner_id: "owner.expired",
            owner_name: "Expired Owner",
            password: "owner correct horse battery staple",
            password_confirmation: "owner correct horse battery staple"
          },
          headers: root_headers,
          as: :json
      end.not_to change(Identity::Infrastructure::Persistence::OwnerIdentityRecord, :count)

      expect(response).to have_http_status(:forbidden)
      expect(response.parsed_body.dig("error", "code")).to eq("step_up_required")
    end
  end

  it "rejects invalid Owner input atomically without consuming the valid step-up" do
    travel_to(Time.utc(2026, 12, 15, 5, 0, 0)) do
      initialize_and_sign_in
      step_up("platform.owner.create")

      owner_count = Identity::Infrastructure::Persistence::OwnerIdentityRecord.count
      event_count = Platform::Administration::Infrastructure::Persistence::EventRecord
        .where(action: "platform.owner.created").count
      post "/api/v1/platform/administration/owners",
        params: {
          owner_id: "??",
          owner_name: "",
          password: "short",
          password_confirmation: "different"
        },
        headers: root_headers,
        as: :json

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body.dig("error", "code")).to eq("invalid_input")
      expect(Identity::Infrastructure::Persistence::OwnerIdentityRecord.count).to eq(owner_count)
      expect(Platform::Administration::Infrastructure::Persistence::EventRecord
        .where(action: "platform.owner.created").count).to eq(event_count)

      post "/api/v1/platform/administration/owners",
        params: {
          owner_id: "owner.corrected",
          owner_name: "Corrected Owner",
          password: "owner correct horse battery staple",
          password_confirmation: "owner correct horse battery staple"
        },
        headers: root_headers,
        as: :json
      expect(response).to have_http_status(:created), response.body
      expect(Identity::Infrastructure::Persistence::OwnerIdentityRecord.count).to eq(owner_count + 1)
      expect(Platform::Administration::Infrastructure::Persistence::EventRecord
        .where(action: "platform.owner.created").count).to eq(event_count + 1)
    end
  end

  it "returns a Vietnamese field-specific conflict without duplicating Owner or audit records" do
    travel_to(Time.utc(2026, 12, 15, 5, 30, 0)) do
      initialize_and_sign_in
      step_up("platform.owner.create")
      input = {
        owner_id: "owner.duplicate",
        owner_name: "Duplicate Owner",
        password: "owner correct horse battery staple",
        password_confirmation: "owner correct horse battery staple"
      }

      post "/api/v1/platform/administration/owners", params: input, headers: root_headers, as: :json
      expect(response).to have_http_status(:created), response.body
      owner_count = Identity::Infrastructure::Persistence::OwnerIdentityRecord.count
      event_count = Platform::Administration::Infrastructure::Persistence::EventRecord
        .where(action: "platform.owner.created").count

      post "/api/v1/platform/administration/owners", params: input, headers: root_headers, as: :json

      expect(response).to have_http_status(:conflict)
      expect(response.parsed_body.dig("error", "code")).to eq("id_taken")
      expect(response.parsed_body.dig("error", "message"))
        .to eq("Mã Owner đã tồn tại. Vui lòng sử dụng mã khác.")
      expect(Identity::Infrastructure::Persistence::OwnerIdentityRecord.count).to eq(owner_count)
      expect(Platform::Administration::Infrastructure::Persistence::EventRecord
        .where(action: "platform.owner.created").count).to eq(event_count)
    end
  end

  it "does not expose Root Branch or Organization mutation routes" do
    travel_to(Time.utc(2026, 12, 15, 5, 0, 0)) do
      initialize_and_sign_in

      post "/api/v1/platform/administration/branches",
        params: {},
        headers: root_headers,
        as: :json
      expect(response).to have_http_status(:not_found)

      post "/api/v1/platform/administration/organizations",
        params: {},
        headers: root_headers,
        as: :json
      expect(response).to have_http_status(:not_found)

      get "/api/v1/platform/administration/organizations",
        headers: root_headers,
        as: :json
      expect(response).to have_http_status(:not_found)
    end
  end

  it "keeps legacy Owner Organization mutations outside the target API namespace" do
    post "/api/v1/owner/administration/organizations", params: {}, as: :json
    expect(response).to have_http_status(:not_found)

    post "/api/v1/owner/administration/branches", params: {}, as: :json
    expect(response).to have_http_status(:not_found)

    post "/api/v1/owner/migration/organization/administration/organizations",
      params: {}, as: :json
    expect(response).to have_http_status(:unauthorized)

    post "/api/v1/owner/migration/organization/administration/branches",
      params: {}, as: :json
    expect(response).to have_http_status(:unauthorized)

    get "/api/v1/platform/migration/organization/administration/organizations", as: :json
    expect(response).to have_http_status(:unauthorized)
  end
end
