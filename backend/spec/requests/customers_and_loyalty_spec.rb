require "rails_helper"

RSpec.describe "Customer and Loyalty API", type: :request do
  let(:organization) { create(:organization_record) }
  let(:brand) { create(:brand_record, organization: organization) }
  let(:branch) { create(:branch_record, brand: brand, organization: organization) }
  let(:approver) { create(:identity_user_record, organization_id: organization.id) }
  let(:password) { "correct horse battery staple" }
  let(:owner) do
    create(:identity_user_record, organization_id: organization.id,
      username: "stage-e-customer-owner", password: password, password_confirmation: password)
  end
  let(:now) { Time.now.utc.change(usec: 0) }
  let!(:role_assignment) do
    Identity::Infrastructure::Persistence::RoleAssignmentRecord.create!(
      user_id: owner.id, organization_id: organization.id, role_code: "owner",
      effective_from: now - 1.hour, owner_approval_reference: SecureRandom.uuid,
      approved_by_user_id: approver.id
    )
  end

  it "registers idempotently, searches with minimized data, opens a privacy case and associates a Draft Order" do
    cookie, csrf = sign_in_owner
    %w[pos.customers.register pos.customers.read pos.customers.service pos.customers.associate
      pos.loyalty.read pos.loyalty.redeem]
      .each { |capability| grant_owner_mfa(capability) }
    input = { data: { display_name: "Synthetic API Customer", phone: "0901234567",
                      email: "synthetic@example.test", preferred_language: "vi" } }
    headers = mutation_headers(cookie, csrf, "stage-e-customer-register-http-0001")

    expect do
      post "/api/v1/branches/#{branch.id}/customers", params: input, headers: headers, as: :json
    end.to change(Customers::Infrastructure::Persistence::CustomerProfileRecord, :count).by(1)
      .and change(Loyalty::Infrastructure::Persistence::LoyaltyAccountRecord, :count).by(1)
    expect(response).to have_http_status(:created), response.body
    customer_id = response.parsed_body.dig("data", "id")

    expect do
      post "/api/v1/branches/#{branch.id}/customers", params: input, headers: headers, as: :json
    end.not_to change(Customers::Infrastructure::Persistence::CustomerProfileRecord, :count)
    expect(response).to have_http_status(:ok), response.body
    expect(response.headers["Idempotent-Replayed"]).to eq("true")

    get "/api/v1/branches/#{branch.id}/customers?q=0901234567", headers: { "Cookie" => cookie }
    expect(response).to have_http_status(:ok), response.body
    expect(response.parsed_body.fetch("data")).to contain_exactly(
      include("id" => customer_id, "phone_masked" => "••••••4567")
    )
    expect(response.body).not_to include("0901234567", "synthetic@example.test")

    privacy_headers = mutation_headers(cookie, csrf, "stage-e-privacy-case-http-0001")
    post "/api/v1/branches/#{branch.id}/customers/#{customer_id}/privacy-cases",
      params: { data: { request_type: "access" } }, headers: privacy_headers, as: :json
    expect(response).to have_http_status(:created), response.body
    expect(response.parsed_body.dig("data", "attributes")).to include(
      "status" => "received", "verification_state" => "pending"
    )
    expect do
      post "/api/v1/branches/#{branch.id}/customers/#{customer_id}/privacy-cases",
        params: { data: { request_type: "access" } }, headers: privacy_headers, as: :json
    end.not_to change(Customers::Infrastructure::Persistence::CustomerPrivacyCaseRecord, :count)
    expect(response).to have_http_status(:ok), response.body
    expect(response.headers["Idempotent-Replayed"]).to eq("true")

    order = Orders::Infrastructure::Persistence::OrderRecord.create!(
      branch_id: branch.id, created_by_actor_id: owner.id, order_number: "AF-STAGE-E-API",
      channel: "takeaway", status: "draft", total_amount: 60_000, currency_code: "VND",
      commercial_schema_version: 1,
      creation_idempotency_key: "stage-e-order-http-fixture",
      creation_request_fingerprint: "a" * 64, created_at: now, updated_at: now
    )
    post "/api/v1/branches/#{branch.id}/orders/#{order.id}/customer-association",
      params: { data: { customer_id: customer_id } },
      headers: mutation_headers(cookie, csrf, "stage-e-associate-http-0001").merge(
        "If-Match" => %Q("v#{order.lock_version}")
      ), as: :json
    expect(response).to have_http_status(:ok), response.body
    expect(response.parsed_body.dig("data", "order", "attributes", "customer_id")).to eq(customer_id)

    get "/api/v1/branches/#{branch.id}/customers/#{customer_id}/loyalty",
      headers: { "Cookie" => cookie }
    expect(response).to have_http_status(:ok), response.body
    expect(response.parsed_body.fetch("data")).to include(
      "customer_id" => customer_id, "points_balance" => 0, "entries" => []
    )

    customer = Customers::Infrastructure::Persistence::ActiveRecordRepository.new
      .profile_for_operation(organization_id: organization.id, customer_id: customer_id)
    Loyalty::Infrastructure::Persistence::ActiveRecordRepository.new.earn_for_payment(
      customer: customer, branch_id: branch.id, actor_id: owner.id,
      payment_id: SecureRandom.uuid, paid_amount: 125_000, now: now + 1.minute
    )
    redemption_headers = mutation_headers(cookie, csrf, "stage-e-redemption-http-0001").merge(
      "If-Match" => %Q("v#{order.reload.lock_version}")
    )
    expect do
      post "/api/v1/branches/#{branch.id}/orders/#{order.id}/loyalty-redemptions",
        params: { data: { customer_id: customer_id, points: 10 } },
        headers: redemption_headers, as: :json
    end.to change(Loyalty::Infrastructure::Persistence::OrderLoyaltyRedemptionRecord, :count).by(1)
      .and change(Loyalty::Infrastructure::Persistence::LoyaltyLedgerEntryRecord, :count).by(1)
    expect(response).to have_http_status(:created), response.body
    expect(response.headers["Idempotent-Replayed"]).to eq("false")

    expect do
      post "/api/v1/branches/#{branch.id}/orders/#{order.id}/loyalty-redemptions",
        params: { data: { customer_id: customer_id, points: 10 } },
        headers: redemption_headers, as: :json
    end.not_to change(Loyalty::Infrastructure::Persistence::LoyaltyLedgerEntryRecord, :count)
    expect(response).to have_http_status(:ok), response.body
    expect(response.headers["Idempotent-Replayed"]).to eq("true")

    post "/api/v1/branches/#{branch.id}/orders/#{order.id}/loyalty-redemptions",
      params: { data: { customer_id: customer_id, points: 11 } },
      headers: redemption_headers, as: :json
    expect(response).to have_http_status(:conflict), response.body
    expect(response.parsed_body.dig("error", "code")).to eq("idempotency_conflict")
  end

  private

  def sign_in_owner
    post "/api/v1/auth/session",
      params: { organization_id: organization.id, username: owner.username, password: password },
      headers: { "Origin" => "http://localhost:5173" }
    expect(response).to have_http_status(:created)
    [ response.headers.fetch("Set-Cookie").split(";", 2).first,
      response.parsed_body.dig("session", "csrf_token") ]
  end

  def grant_owner_mfa(action_code)
    session = Identity::Infrastructure::Persistence::AuthenticationSessionRecord.find_by!(user_id: owner.id)
    Identity::Infrastructure::Persistence::SessionMfaAssuranceRecord.create!(
      session_id: session.id, user_id: owner.id, organization_id: organization.id,
      branch_id: nil, action_code: action_code, factor_class: "test",
      verified_at: now - 1.minute, expires_at: now + 5.minutes
    )
  end

  def mutation_headers(cookie, csrf, idempotency_key)
    { "Cookie" => cookie, "Origin" => "http://localhost:5173",
      "X-CSRF-Token" => csrf, "Idempotency-Key" => idempotency_key }
  end
end
