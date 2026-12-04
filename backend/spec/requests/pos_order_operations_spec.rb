require "rails_helper"

RSpec.describe "POS Order operations API", type: :request do
  let(:organization) { create(:organization_record) }
  let(:brand) { create(:brand_record, organization: organization) }
  let(:branch) { create(:branch_record, brand: brand) }
  let(:approver) { create(:identity_user_record, organization_id: organization.id) }
  let(:password) { "correct horse battery staple" }
  let(:owner) do
    create(
      :identity_user_record,
      organization_id: organization.id,
      username: "pos-order-operations-owner",
      password: password,
      password_confirmation: password
    )
  end
  let(:now) { Time.now.utc.change(usec: 0) }
  let!(:role_assignment) do
    Identity::Infrastructure::Persistence::RoleAssignmentRecord.create!(
      user_id: owner.id,
      organization_id: organization.id,
      role_code: "owner",
      effective_from: now - 1.hour,
      owner_approval_reference: SecureRandom.uuid,
      approved_by_user_id: approver.id
    )
  end

  it "creates, edits, and confirms an Order using only server-derived commercial terms" do
    variant = create_sellable_variant
    cookie, csrf = sign_in_owner
    %w[pos.orders.create pos.orders.update pos.orders.confirm].each { |capability| grant_owner_mfa(capability) }
    headers = mutation_headers(cookie, csrf)

    post "/api/v1/branches/#{branch.id}/orders",
      params: { data: { channel: "takeaway", currency_code: "VND" } },
      headers: headers.merge("Idempotency-Key" => "order-create-request-001")

    expect(response).to have_http_status(:created), response.body
    order_id = response.parsed_body.dig("data", "id")
    expect(response.parsed_body.dig("data", "attributes", "total", "amount")).to eq("0")
    expect(Payments::Infrastructure::Persistence::PaymentRecord.where(order_id: order_id)).to be_empty

    post "/api/v1/branches/#{branch.id}/orders/#{order_id}/items",
      params: { data: { variant_id: variant.id, selections: {}, quantity: 2, note: "less ice" } },
      headers: headers.merge(
        "Idempotency-Key" => "order-add-item-request-001",
        "If-Match" => '"v0"'
      )

    expect(response).to have_http_status(:created), response.body
    expect(response.parsed_body.dig("data", "attributes", "total", "amount")).to eq("66000")
    item = response.parsed_body.dig("data", "attributes", "items", 0)
    expect(item).to include("quantity" => 2)
    expect(item.dig("unit_price", "amount")).to eq("33000")
    expect(item.dig("commercial_evidence", "publication_decision_reference")).to be_present

    post "/api/v1/branches/#{branch.id}/orders/#{order_id}/confirmations",
      params: {},
      headers: headers.merge(
        "Idempotency-Key" => "order-confirm-request-001",
        "If-Match" => '"v1"'
      )

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.dig("data", "attributes", "status")).to eq("confirmed")
    expect(response.parsed_body.dig("data", "attributes", "items", 0, "confirmed_at")).to be_present
    payment = Payments::Infrastructure::Persistence::PaymentRecord.find_by!(order_id: order_id)
    expect(payment).to have_attributes(target_amount: 66_000, currency_code: "VND")
    expect(response.parsed_body.dig("meta", "payment_reference")).to eq(payment.id)
  end

  it "rejects client prices, missing mutation proofs, and another Organization Branch" do
    cookie, csrf = sign_in_owner
    grant_owner_mfa("pos.orders.create")
    headers = mutation_headers(cookie, csrf)

    post "/api/v1/branches/#{branch.id}/orders",
      params: { data: { channel: "takeaway", currency_code: "VND", total_amount: "1" } },
      headers: headers.merge("Idempotency-Key" => "order-create-client-price")
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.parsed_body.dig("error", "code")).to eq("invalid_request")

    post "/api/v1/branches/#{branch.id}/orders",
      params: { data: { channel: "takeaway" } },
      headers: { "Cookie" => cookie }
    expect(response).to have_http_status(:unprocessable_content)

    other_branch = create(:branch_record)
    post "/api/v1/branches/#{other_branch.id}/orders",
      params: { data: { channel: "takeaway" } },
      headers: headers.merge("Idempotency-Key" => "order-create-other-branch")
    expect(response).to have_http_status(:not_found)
  end

  private

  def sign_in_owner
    post "/api/v1/auth/session",
      params: { organization_id: organization.id, username: owner.username, password: password },
      headers: { "Origin" => "http://localhost:5173" }
    expect(response).to have_http_status(:created)
    [
      response.headers.fetch("Set-Cookie").split(";", 2).first,
      response.parsed_body.dig("session", "csrf_token")
    ]
  end

  def grant_owner_mfa(action_code)
    session = Identity::Infrastructure::Persistence::AuthenticationSessionRecord.find_by!(user_id: owner.id)
    Identity::Infrastructure::Persistence::SessionMfaAssuranceRecord.create!(
      session_id: session.id,
      user_id: owner.id,
      organization_id: organization.id,
      branch_id: nil,
      action_code: action_code,
      factor_class: "test",
      verified_at: now - 1.minute,
      expires_at: now + 5.minutes
    )
  end

  def mutation_headers(cookie, csrf)
    {
      "Cookie" => cookie,
      "Origin" => "http://localhost:5173",
      "X-CSRF-Token" => csrf
    }
  end

  def create_sellable_variant
    category = create(:category_record, brand_record: brand, name: "Coffee")
    category.update!(lifecycle_status: "active")
    product = create(:product_record, category: category, name: "Cold Brew")
    product.update!(lifecycle_status: "active")
    variant = create(:product_variant_record, product: product, name: "Regular", customer_visible: true)
    variant.update!(lifecycle_status: "active")
    create(
      :catalog_branch_assortment_record,
      branch_record: branch,
      variant_record: variant,
      included: true,
      available: true
    )
    create(
      :catalog_price_version_record,
      branch_record: branch,
      variant_record: variant,
      amount_minor: 33_000,
      lifecycle_status: "published",
      effective_from: now - 1.hour,
      submitted_at: now - 3.hours,
      published_at: now - 2.hours,
      publication_decision_reference: SecureRandom.uuid
    )
    Catalog::Infrastructure::Persistence::BranchMenuRecord.create!(
      organization_id: organization.id,
      brand_id: brand.id,
      branch_id: branch.id,
      publication_status: "published",
      published_at: now - 30.minutes,
      publication_revision: 1
    )
    variant
  end
end
