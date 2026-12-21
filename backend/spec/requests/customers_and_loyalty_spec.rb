require "rails_helper"

RSpec.describe "Customer and Loyalty API", type: :request do
  let(:brand) { create(:brand_record) }
  let(:branch) { create(:branch_record, brand: brand) }
  let(:approver) { create(:identity_user_record, brand_id: brand.id) }
  let(:password) { "correct horse battery staple" }
  let(:owner) do
    create(:identity_user_record, brand_id: brand.id,
      username: "stage-e-customer-owner", password: password, password_confirmation: password)
  end
  let(:now) { Time.now.utc.change(usec: 0) }
  let!(:workforce_membership) do
    create_permission_profile_membership(user: owner, branch:)
  end

  it "registers idempotently, searches within scope, opens a privacy case and associates a Draft Order" do
    cookie, csrf = sign_in_owner
    %w[pos.customers.register pos.customers.read pos.customers.service pos.customers.associate
      pos.loyalty.read pos.loyalty.redeem]
      .each { |capability| grant_workforce_capability(capability) }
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
      include("id" => customer_id, "phone_masked" => "••••••4567", "phone" => "0901234567")
    )
    expect(response.body).not_to include("synthetic@example.test")

    get "/api/v1/branches/#{branch.id}/customers?q=#{customer_id}", headers: { "Cookie" => cookie }
    expect(response).to have_http_status(:ok), response.body
    expect(response.parsed_body.fetch("data")).to be_empty

    get "/api/v1/branches/#{branch.id}/customers/#{customer_id}", headers: { "Cookie" => cookie }
    expect(response).to have_http_status(:ok), response.body
    expect(response.body).to include("0901234567")
    expect(response.body).not_to include("synthetic@example.test", "customer_code")

    other_brand = create(:brand_record)
    foreign_branch = create(:branch_record, brand: other_brand)
    foreign_actor = create(:identity_user_record, brand_id: other_brand.id)
    foreign_customer, = Customers::Infrastructure::Persistence::ActiveRecordRepository.new.register(
      brand_id: other_brand.id, branch_id: foreign_branch.id, actor_id: foreign_actor.id,
      attributes: { display_name: "Khách thương hiệu khác", phone: "0901234567" },
      idempotency_key: "stage-e-foreign-customer-0001", now: now
    )
    get "/api/v1/branches/#{branch.id}/customers/#{foreign_customer.fetch(:id)}", headers: { "Cookie" => cookie }
    expect(response).to have_http_status(:not_found)
    get "/api/v1/branches/#{foreign_branch.id}/customers?q=0901234567", headers: { "Cookie" => cookie }
    expect(response).to have_http_status(:not_found)
    get "/api/v1/branches/#{foreign_branch.id}/customers/#{customer_id}", headers: { "Cookie" => cookie }
    expect(response).to have_http_status(:not_found)

    expect do
      post "/api/v1/branches/#{branch.id}/customers", params: input,
        headers: mutation_headers(cookie, csrf, "stage-e-duplicate-phone-http-0001"), as: :json
    end.not_to change(Customers::Infrastructure::Persistence::CustomerProfileRecord, :count)
    expect(response.parsed_body.dig("error", "code")).to eq("customer_phone_unavailable")

    [ { display_name: "", phone: "0901234568" },
      { display_name: "Khách thử", phone: "" },
      { display_name: "Khách thử", phone: "123" } ].each_with_index do |attributes, index|
      expect do
        post "/api/v1/branches/#{branch.id}/customers", params: { data: attributes },
          headers: mutation_headers(cookie, csrf, "stage-e-invalid-customer-http-#{index}"), as: :json
      end.not_to change(Customers::Infrastructure::Persistence::CustomerProfileRecord, :count)
      expect(response).not_to have_http_status(:created)
    end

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

    grant_workforce_capability("pos.customers.manage")
    patch "/api/v1/branches/#{branch.id}/customers/#{customer_id}",
      params: { data: { phone: "0912345678" } },
      headers: mutation_headers(cookie, csrf, "stage-e-customer-correction-http-0001")
        .merge("If-Match" => '"v0"'), as: :json
    expect(response).to have_http_status(:ok), response.body
    expect(response.parsed_body.dig("data", "id")).to eq(customer_id)
    expect(response.parsed_body.dig("data", "attributes", "phone")).to eq("0912345678")
    expect(order.reload.customer_profile_id).to eq(customer_id)
    get "/api/v1/branches/#{branch.id}/customers?q=0912345678", headers: { "Cookie" => cookie }
    expect(response).to have_http_status(:ok), response.body
    expect(response.parsed_body.fetch("data")).to contain_exactly(
      include("id" => customer_id, "phone" => "0912345678")
    )

    other_staff = create(:identity_user_record, brand_id: brand.id)
    same_day_order = Orders::Infrastructure::Persistence::OrderRecord.create!(
      branch_id: branch.id, created_by_actor_id: other_staff.id,
      customer_profile_id: customer_id, order_number: "AF-STAGE-E-SAME-DAY",
      channel: "takeaway", status: "confirmed", total_amount: 70_000,
      currency_code: "VND", commercial_schema_version: 1,
      creation_idempotency_key: "stage-e-same-day-order",
      creation_request_fingerprint: "b" * 64, created_at: Time.current, updated_at: Time.current
    )
    previous_day_order = Orders::Infrastructure::Persistence::OrderRecord.create!(
      branch_id: branch.id, created_by_actor_id: other_staff.id,
      customer_profile_id: customer_id, order_number: "AF-STAGE-E-PREVIOUS-DAY",
      channel: "takeaway", status: "confirmed", total_amount: 90_000,
      currency_code: "VND", commercial_schema_version: 1,
      creation_idempotency_key: "stage-e-previous-day-order",
      creation_request_fingerprint: "c" * 64,
      created_at: 2.days.ago, updated_at: 2.days.ago
    )

    get "/api/v1/branches/#{branch.id}/customers/#{customer_id}/purchase-history",
      headers: { "Cookie" => cookie }
    expect(response).to have_http_status(:ok), response.body
    staff_history_ids = response.parsed_body.fetch("data").pluck("id")
    expect(staff_history_ids).to include(order.id.to_s, same_day_order.id.to_s)
    expect(staff_history_ids).not_to include(previous_day_order.id.to_s)

    other_branch = create(:branch_record, brand: brand)
    get "/api/v1/branches/#{other_branch.id}/customers?q=0901234567", headers: { "Cookie" => cookie }
    expect(response).to have_http_status(:not_found)
    get "/api/v1/branches/#{other_branch.id}/customers/#{customer_id}/purchase-history",
      headers: { "Cookie" => cookie }
    expect(response).to have_http_status(:not_found), response.body

    grant_workforce_capability("pos.orders.history.read")
    get "/api/v1/branches/#{branch.id}/customers/#{customer_id}/purchase-history",
      headers: { "Cookie" => cookie }
    expect(response).to have_http_status(:ok), response.body
    expect(response.parsed_body.fetch("data").pluck("id"))
      .to include(previous_day_order.id.to_s)

    get "/api/v1/branches/#{branch.id}/customers/#{customer_id}/loyalty",
      headers: { "Cookie" => cookie }
    expect(response).to have_http_status(:ok), response.body
    expect(response.parsed_body.fetch("data")).to include(
      "customer_id" => customer_id, "points_balance" => 0, "entries" => []
    )

    customer = Customers::Infrastructure::Persistence::ActiveRecordRepository.new
      .profile_for_operation(brand_id: brand.id, customer_id: customer_id)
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

  it "returns payment-backed customer revenue without counting cancelled or unpaid orders" do
    cookie, = sign_in_owner
    grant_workforce_capability("pos.customers.read")
    customer, = Customers::Infrastructure::Persistence::ActiveRecordRepository.new.register(
      brand_id: brand.id, branch_id: branch.id, actor_id: owner.id,
      attributes: { display_name: "Khách có doanh thu", phone: "0907654321" },
      idempotency_key: "stage-e-revenue-customer-0001", now: now
    )

    paid_order = Orders::Infrastructure::Persistence::OrderRecord.create!(
      branch_id: branch.id, created_by_actor_id: owner.id, customer_profile_id: customer.fetch(:id),
      order_number: "AF-STAGE-E-REVENUE-PAID", channel: "takeaway", status: "confirmed",
      total_amount: 100_000, currency_code: "VND", commercial_schema_version: 1,
      creation_idempotency_key: "stage-e-revenue-order-paid",
      creation_request_fingerprint: "d" * 64, created_at: now, updated_at: now
    )
    Payments::Infrastructure::Persistence::PaymentRecord.create!(
      order_id: paid_order.id, funding_status: "partially_refunded", attempt_activity: "idle",
      target_amount: 100_000, successful_amount: 100_000, refunded_amount: 20_000,
      currency_code: "VND", created_at: now, updated_at: now
    )

    Orders::Infrastructure::Persistence::OrderRecord.create!(
      branch_id: branch.id, created_by_actor_id: owner.id, customer_profile_id: customer.fetch(:id),
      order_number: "AF-STAGE-E-REVENUE-CANCELLED", channel: "takeaway", status: "cancelled",
      total_amount: 250_000, currency_code: "VND", commercial_schema_version: 1,
      creation_idempotency_key: "stage-e-revenue-order-cancelled",
      creation_request_fingerprint: "e" * 64, created_at: now, updated_at: now
    )
    Orders::Infrastructure::Persistence::OrderRecord.create!(
      branch_id: branch.id, created_by_actor_id: owner.id, customer_profile_id: customer.fetch(:id),
      order_number: "AF-STAGE-E-REVENUE-UNPAID", channel: "takeaway", status: "confirmed",
      total_amount: 300_000, currency_code: "VND", commercial_schema_version: 1,
      creation_idempotency_key: "stage-e-revenue-order-unpaid",
      creation_request_fingerprint: "f" * 64, created_at: now, updated_at: now
    )

    get "/api/v1/branches/#{branch.id}/customers/#{customer.fetch(:id)}/purchase-history",
      headers: { "Cookie" => cookie }

    expect(response).to have_http_status(:ok), response.body
    expect(response.parsed_body.dig("meta", "total_revenue_amount")).to eq(80_000)
    expect(response.parsed_body.fetch("data")).to include(
      include("order_number" => "AF-STAGE-E-REVENUE-PAID", "revenue_amount" => 80_000),
      include("order_number" => "AF-STAGE-E-REVENUE-CANCELLED", "revenue_amount" => 0),
      include("order_number" => "AF-STAGE-E-REVENUE-UNPAID", "revenue_amount" => 0)
    )
  end

  private

  def sign_in_owner
    post "/api/v1/auth/session",
      params: { brand_id: brand.id, username: owner.username, password: password },
      headers: { "Origin" => "http://localhost:5173" }
    expect(response).to have_http_status(:created)
    cookie = response.headers.fetch("Set-Cookie").split(";", 2).first
    csrf = response.parsed_body.dig("session", "csrf_token")
    select_permission_profile_branch(membership: workforce_membership, csrf_token: csrf, cookie:)
    [ cookie, csrf ]
  end

  def grant_workforce_capability(action_code)
    grant_permission_profile_capability(membership: workforce_membership, capability: action_code)
  end

  def mutation_headers(cookie, csrf, idempotency_key)
    { "Cookie" => cookie, "Origin" => "http://localhost:5173",
      "X-CSRF-Token" => csrf, "Idempotency-Key" => idempotency_key }
  end
end
