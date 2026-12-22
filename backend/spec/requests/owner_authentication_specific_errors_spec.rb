require "rails_helper"

RSpec.describe "Owner authentication failure contract", type: :request do
  # Keep this contract spec isolated from the shared test-suite IP bucket. The
  # production limiter remains unchanged; only this request spec uses a
  # reserved documentation IP so failures from unrelated authentication specs
  # cannot turn the classification assertions into a rate-limit assertion.
  let(:origin_headers) do
    {
      "Origin" => "http://localhost:5173",
      "REMOTE_ADDR" => "198.51.100.42"
    }
  end
  let(:password) { "correct horse battery staple" }
  let!(:brand) do
    BrandManagement::Infrastructure::Persistence::BrandRecord.create!(
      name: "Owner Error Brand", slug: "owner-error-brand", platform_status: "active"
    )
  end
  let!(:owner) do
    Identity::Infrastructure::Persistence::OwnerIdentityRecord.create!(
      owner_code: "owner.error",
      display_name: "Owner Error",
      password:,
      password_confirmation: password,
      password_changed_at: Time.current,
      status: "active",
      activated_at: Time.current
    )
  end

  before do
    Identity::Infrastructure::Persistence::OwnerBrandAssignmentRecord.create!(
      owner_identity: owner,
      brand_id: brand.id,
      status: "active",
      assigned_at: Time.current,
      assigned_by_type: "system_migration",
      assigned_by_id: SecureRandom.uuid
    )
  end

  it "returns a stable Vietnamese error for each normal Owner sign-in cause" do
    inactive_brand = BrandManagement::Infrastructure::Persistence::BrandRecord.create!(
      name: "Inactive Owner Brand", slug: "inactive-owner-brand", platform_status: "suspended"
    )
    inactive_owner = Identity::Infrastructure::Persistence::OwnerIdentityRecord.create!(
      owner_code: "owner.inactive.error",
      display_name: "Inactive Owner",
      password:,
      password_confirmation: password,
      password_changed_at: Time.current,
      status: "suspended",
      activated_at: Time.current
    )
    unassigned_owner = Identity::Infrastructure::Persistence::OwnerIdentityRecord.create!(
      owner_code: "owner.unassigned.error",
      display_name: "Unassigned Owner",
      password:,
      password_confirmation: password,
      password_changed_at: Time.current,
      status: "active",
      activated_at: Time.current
    )

    cases = [
      [ SecureRandom.uuid, owner.owner_code, password, "brand_not_found", "Mã thương hiệu không tồn tại hoặc đã ngừng hoạt động." ],
      [ inactive_brand.slug, owner.owner_code, password, "brand_inactive", "Mã thương hiệu không tồn tại hoặc đã ngừng hoạt động." ],
      [ brand.slug, "owner.unknown.error", password, "account_not_found", "Tài khoản không tồn tại trong thương hiệu này." ],
      [ brand.slug, inactive_owner.owner_code, password, "account_inactive", "Tài khoản đã bị khóa hoặc ngừng hoạt động." ],
      [ brand.slug, owner.owner_code, "wrong password value", "invalid_password", "Mật khẩu không đúng." ],
      [ brand.slug, unassigned_owner.owner_code, password, "membership_not_found", "Tài khoản chưa được phân công vào thương hiệu/chi nhánh này." ]
    ]

    cases.each_with_index do |(brand_identifier, owner_identifier, submitted_password, code, message), index|
      post "/api/v1/owner/authentication/verification",
        params: { brand_id: brand_identifier, owner_id: owner_identifier, password: submitted_password },
        headers: origin_headers.merge("REMOTE_ADDR" => "198.51.100.#{42 + index}"),
        as: :json

      expect(response).to have_http_status(:unauthorized), response.body
      expect(response.parsed_body.dig("error", "code")).to eq(code)
      expect(response.parsed_body.dig("error", "message")).to eq(message)
      expect(response.body).not_to include(owner.id, brand.id, "password_digest", "stack trace")
      expect(response.headers["Cache-Control"]).to include("no-store")
    end
  end

  it "does not change the Root authentication route" do
    post "/api/v1/platform/root/authentication/verification",
      params: { account_identifier: "missing-root", pin: "00000000", totp_code: "000000" },
      headers: origin_headers,
      as: :json

    expect(response).to have_http_status(:unauthorized)
    expect(response.parsed_body.dig("error", "code")).not_to be_in(
      %w[brand_not_found brand_inactive account_not_found account_inactive invalid_password membership_not_found]
    )
  end
end
