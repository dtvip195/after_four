require "rails_helper"

RSpec.describe "POS Order read API", type: :request do
  include ActiveSupport::Testing::TimeHelpers

  let(:brand) { create(:brand_record) }
  let(:branch) { create(:branch_record, brand: brand) }
  let(:beneficiary_owner) do
    Identity::Infrastructure::Persistence::OwnerIdentityRecord.create!(
      owner_code: "pos-read-beneficiary-owner",
      email: "pos-read-beneficiary-owner@example.test",
      display_name: "POS Read Beneficiary Owner",
      status: "active",
      activated_at: now
    )
  end
  let(:approver) do
    Identity::Infrastructure::Persistence::OwnerBrandAssignmentRecord.create!(
      owner_identity: beneficiary_owner,
      brand_id: brand.id,
      status: "active",
      assigned_at: now,
      assigned_by_type: "system_migration",
      assigned_by_id: SecureRandom.uuid
    )
  end
  let(:password) { "correct horse battery staple" }
  let(:owner) do
    create(
      :identity_user_record,
      brand_id: brand.id,
      username: "pos-read-owner",
      password: password,
      password_confirmation: password
    )
  end
  let(:now) { Time.now.utc.change(usec: 0) }
  let(:permission_profile_system_key) { nil }
  let!(:workforce_membership) do
    create_permission_profile_membership(
      user: owner,
      branch:,
      system_key: permission_profile_system_key
    )
  end
  let!(:order) do
    Orders::Infrastructure::Persistence::OrderRecord.create!(
      branch_id: branch.id,
      created_by_actor_id: owner.id,
      order_number: "AF-READ-0001",
      channel: "takeaway",
      status: "confirmed",
      total_amount: 85_000,
      currency_code: "VND",
      creation_idempotency_key: "pos-read-request-fixture",
      creation_request_fingerprint: "a" * 64,
      created_at: now - 10.minutes,
      updated_at: now - 5.minutes
    )
  end

  it "returns an explicit Order DTO to an authenticated workforce user with the exact capability" do
    cookie = sign_in_owner
    grant_workforce_capability("pos.orders.read")

    get "/api/v1/branches/#{branch.id}/orders/#{order.id}", headers: { "Cookie" => cookie }

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.fetch("data")).to eq(
      "type" => "order",
      "id" => order.id,
      "version" => order.lock_version,
      "attributes" => {
        "branch_id" => branch.id,
        "order_number" => "AF-READ-0001",
        "channel" => "takeaway",
        "table_reference" => nil,
        "status" => "confirmed",
        "total" => { "amount" => "85000", "currency" => "VND" },
        "gross_total" => { "amount" => "85000", "currency" => "VND" },
        "loyalty_redemption" => { "amount" => "0", "currency" => "VND" },
        "customer_id" => nil,
        "items" => [],
        "confirmed_at" => nil,
        "payment_expires_at" => nil,
        "created_at" => order.created_at.iso8601(6),
        "updated_at" => order.updated_at.iso8601(6)
      }
    )
    expect(response.parsed_body.dig("meta", "request_id")).to be_present
    expect(response.body).not_to include(
      "created_by_actor_id", "creation_idempotency_key", "creation_request_fingerprint"
    )
  end

  it "publishes non-sensitive POS capabilities from the selected Permission Profile" do
    cookie = sign_in_owner

    get "/api/v1/pos/catalog-contexts", headers: { "Cookie" => cookie }
    expect(response).to have_http_status(:not_found)
    expect(response.parsed_body.dig("error", "code")).to eq("resource_not_found")

    grant_workforce_capability("pos.catalog.menu.read")
    get "/api/v1/pos/catalog-contexts", headers: { "Cookie" => cookie }

    expect(response).to have_http_status(:ok)
    capabilities = response.parsed_body.dig(
      "data", "attributes", "brands", 0, "branches", 0, "capabilities"
    )
    expect(capabilities).to eq([ "pos.catalog.menu.read" ])
  end

  it "rejects an unauthenticated or revoked Session with the canonical envelope" do
    get "/api/v1/branches/#{branch.id}/orders/#{order.id}"

    expect(response).to have_http_status(:unauthorized)
    expect(response.parsed_body.dig("error", "code")).to eq("authentication_required")

    cookie = sign_in_owner
    grant_workforce_capability("pos.orders.read")
    Identity::Infrastructure::Persistence::AuthenticationSessionRecord
      .find_by!(user_id: owner.id)
      .update!(revoked_at: now, revocation_reason: "request_spec")

    get "/api/v1/branches/#{branch.id}/orders/#{order.id}", headers: { "Cookie" => cookie }

    expect(response).to have_http_status(:unauthorized)
    expect(response.parsed_body.dig("error", "code")).to eq("authentication_required")
  end

  it "rejects an idle-expired Session before issuing a trusted authorization context" do
    cookie = sign_in_owner
    grant_workforce_capability("pos.orders.read")
    expire_owner_session_by_idle_timeout!

    expect_expired_session_rejected_without_authorization(cookie)
  end

  it "rejects a Session at its absolute expiry boundary before issuing a trusted authorization context" do
    cookie = sign_in_owner
    grant_workforce_capability("pos.orders.read")

    at_owner_session_absolute_expiry do
      expect_expired_session_rejected_without_authorization(cookie)
    end
  end

  it "fails closed when the selected Permission Profile lacks the exact capability" do
    cookie = sign_in_owner

    get "/api/v1/branches/#{branch.id}/orders/#{order.id}", headers: { "Cookie" => cookie }

    expect(response).to have_http_status(:not_found)
    expect(response.parsed_body.dig("error", "code")).to eq("resource_not_found")

    grant_workforce_capability("pos.payments.read")
    get "/api/v1/branches/#{branch.id}/orders/#{order.id}", headers: { "Cookie" => cookie }

    expect(response).to have_http_status(:not_found)
    expect(response.parsed_body.dig("error", "code")).to eq("resource_not_found")

    grant_workforce_capability("pos.orders.read")
    get "/api/v1/branches/#{branch.id}/orders/#{order.id}", headers: { "Cookie" => cookie }

    expect(response).to have_http_status(:ok)
  end

  it "ignores client-supplied actor, role, Brand, and capability claims" do
    cookie = sign_in_owner
    grant_workforce_capability("pos.orders.read")

    get "/api/v1/branches/#{branch.id}/orders/#{order.id}",
      params: {
        actor_id: SecureRandom.uuid,
        role: "staff",
        brand_id: SecureRandom.uuid,
        capability: "pos.payments.read"
      },
      headers: { "Cookie" => cookie }

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.dig("data", "id")).to eq(order.id)
  end

  it "lists Orders with stable opaque keyset pagination and a unique tie-breaker" do
    first_tied = create_order(
      id: "11111111-1111-4111-8111-111111111111",
      order_number: "AF-READ-TIED-1",
      updated_at: now - 1.minute
    )
    second_tied = create_order(
      id: "22222222-2222-4222-8222-222222222222",
      order_number: "AF-READ-TIED-2",
      updated_at: now - 1.minute
    )
    oldest = create_order(
      id: "33333333-3333-4333-8333-333333333333",
      order_number: "AF-READ-OLDEST",
      updated_at: now - 10.minutes
    )
    cookie = sign_in_owner
    grant_workforce_capability("pos.orders.read")

    get "/api/v1/branches/#{branch.id}/orders",
      params: { page: { limit: 2 } },
      headers: { "Cookie" => cookie }

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.fetch("data").map { |item| item.fetch("id") })
      .to eq([ first_tied.id, second_tied.id ])
    cursor = response.parsed_body.dig("meta", "page", "next_cursor")
    expect(cursor).to be_a(String)
    expect(cursor).not_to include(first_tied.id, second_tied.id, branch.id)
    expect(response.parsed_body.dig("meta", "page")).to include("limit" => 2, "has_more" => true)
    expect(response.parsed_body.dig("meta", "page")).not_to have_key("total")

    get "/api/v1/branches/#{branch.id}/orders",
      params: { page: { limit: 2, after: cursor } },
      headers: { "Cookie" => cookie }

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.fetch("data").map { |item| item.fetch("id") })
      .to eq([ order.id, oldest.id ])
    expect(response.parsed_body.dig("meta", "page", "next_cursor")).to be_nil
    expect(response.parsed_body.dig("meta", "page", "has_more")).to be(false)
  end

  it "limits Staff-compatible collection, direct Order, and Payment reads to the current Branch day" do
    old_order = create_order(
      id: "88888888-8888-4888-8888-888888888888",
      order_number: "AF-READ-PREVIOUS-DAY",
      updated_at: now - 2.days
    )
    Payments::Infrastructure::Persistence::PaymentRecord.create!(
      order_id: old_order.id,
      funding_status: "unpaid",
      attempt_activity: "idle",
      target_amount: 85_000,
      successful_amount: 0,
      refunded_amount: 0,
      currency_code: "VND",
      created_at: now - 2.days,
      updated_at: now - 2.days
    )
    cookie = sign_in_owner
    grant_workforce_capability("pos.orders.read")
    grant_workforce_capability("pos.payments.read")

    get "/api/v1/branches/#{branch.id}/orders", headers: { "Cookie" => cookie }

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.fetch("data").map { |item| item.fetch("id") }).to include(order.id)
    expect(response.parsed_body.fetch("data").map { |item| item.fetch("id") }).not_to include(old_order.id)

    get "/api/v1/branches/#{branch.id}/orders/#{old_order.id}", headers: { "Cookie" => cookie }
    expect(response).to have_http_status(:not_found)
    expect(response.parsed_body.dig("error", "code")).to eq("resource_not_found")

    get "/api/v1/branches/#{branch.id}/orders/#{old_order.id}/payment", headers: { "Cookie" => cookie }
    expect(response).to have_http_status(:not_found)
    expect(response.parsed_body.dig("error", "code")).to eq("resource_not_found")
  end

  context "with the exact Order history capability" do
    it "allows collection and direct reads across prior Branch days without consulting a role key" do
      old_order = create_order(
        id: "99999999-9999-4999-8999-999999999999",
        order_number: "AF-MANAGER-HISTORY",
        updated_at: now - 2.days
      )
      cookie = sign_in_owner
      grant_workforce_capability("pos.orders.read")
      grant_workforce_capability("pos.orders.history.read")

      get "/api/v1/branches/#{branch.id}/orders", headers: { "Cookie" => cookie }
      expect(response).to have_http_status(:ok)
      expect(response.parsed_body.fetch("data").map { |item| item.fetch("id") }).to include(old_order.id)

      get "/api/v1/branches/#{branch.id}/orders/#{old_order.id}", headers: { "Cookie" => cookie }
      expect(response).to have_http_status(:ok)
      expect(response.parsed_body.dig("data", "id")).to eq(old_order.id)
    end
  end

  it "rejects tampered cursors and replay against another Branch or filter" do
    create_order(
      id: "44444444-4444-4444-8444-444444444444",
      order_number: "AF-CURSOR-BINDING",
      updated_at: now - 1.minute
    )
    cookie = sign_in_owner
    grant_workforce_capability("pos.orders.read")
    get "/api/v1/branches/#{branch.id}/orders",
      params: { page: { limit: 1 }, filter: { status: "confirmed" } },
      headers: { "Cookie" => cookie }
    cursor = response.parsed_body.dig("meta", "page", "next_cursor")
    expect(cursor).to be_a(String)

    tampered = cursor.sub(/\A./) { |character| character == "A" ? "B" : "A" }
    get "/api/v1/branches/#{branch.id}/orders",
      params: { page: { limit: 1, after: tampered }, filter: { status: "confirmed" } },
      headers: { "Cookie" => cookie }
    expect(response).to have_http_status(:bad_request)
    expect(response.parsed_body.dig("error", "code")).to eq("invalid_cursor")

    other_branch = create(:branch_record, brand: brand)
    other_membership = create_permission_profile_membership(user: owner, branch: other_branch)
    grant_permission_profile_capability(
      membership: other_membership,
      capability: "pos.orders.read"
    )
    start_separate_brand_operational_browser
    other_cookie = sign_in_owner(membership: other_membership)
    get "/api/v1/branches/#{other_branch.id}/orders",
      params: { page: { limit: 1, after: cursor }, filter: { status: "confirmed" } },
      headers: { "Cookie" => other_cookie }
    expect(response).to have_http_status(:bad_request)
    expect(response.parsed_body.dig("error", "code")).to eq("invalid_cursor")

    get "/api/v1/branches/#{branch.id}/orders",
      params: { page: { limit: 1, after: cursor }, filter: { status: "draft" } },
      headers: { "Cookie" => cookie }
    expect(response).to have_http_status(:bad_request)
    expect(response.parsed_body.dig("error", "code")).to eq("invalid_cursor")
  end

  it "rejects offset pagination and returns an explicit empty terminal page" do
    cookie = sign_in_owner
    grant_workforce_capability("pos.orders.read")

    get "/api/v1/branches/#{branch.id}/orders", headers: { "Cookie" => cookie }
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.dig("meta", "page", "limit")).to eq(25)

    get "/api/v1/branches/#{branch.id}/orders", params: { page: 1 }, headers: { "Cookie" => cookie }

    expect(response).to have_http_status(:bad_request)
    expect(response.parsed_body.dig("error", "code")).to eq("invalid_filter")

    get "/api/v1/branches/#{branch.id}/orders",
      params: { page: { limit: 10 }, filter: { status: "cancelled" } },
      headers: { "Cookie" => cookie }

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.fetch("data")).to eq([])
    expect(response.parsed_body.dig("meta", "page")).to eq(
      "limit" => 10,
      "next_cursor" => nil,
      "has_more" => false
    )
  end

  it "returns safe Payment and Preparation Dispatch status DTOs with exact capabilities" do
    payment = Payments::Infrastructure::Persistence::PaymentRecord.create!(
      order_id: order.id,
      funding_status: "fully_paid",
      attempt_activity: "idle",
      target_amount: 85_000,
      successful_amount: 85_000,
      refunded_amount: 0,
      currency_code: "VND",
      fully_settled_at: now - 4.minutes,
      created_at: now - 5.minutes,
      updated_at: now - 4.minutes
    )
    dispatch = Preparation::Infrastructure::Persistence::DispatchRecord.create!(
      order_id: order.id,
      payment_id: payment.id,
      branch_id: branch.id,
      status: "pending",
      idempotency_key: "pos-read-dispatch-fixture",
      requested_at: now - 3.minutes,
      created_at: now - 3.minutes,
      updated_at: now - 3.minutes
    )
    cookie = sign_in_owner
    grant_workforce_capability("pos.payments.read")

    get "/api/v1/branches/#{branch.id}/orders/#{order.id}/payment", headers: { "Cookie" => cookie }

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.fetch("data")).to eq(
      "type" => "payment_status",
      "id" => order.id,
      "attributes" => {
        "order_id" => order.id,
        "funding_status" => "fully_paid",
        "attempt_activity" => "idle",
        "amounts" => {
          "target" => { "amount" => "85000", "currency" => "VND" },
          "successful" => { "amount" => "85000", "currency" => "VND" },
          "refunded" => { "amount" => "0", "currency" => "VND" }
        },
        "fully_settled_at" => payment.fully_settled_at.iso8601(6),
        "updated_at" => payment.updated_at.iso8601(6)
      }
    )
    expect(response.body).not_to include("lock_version", "provider", "idempotency", payment.id)

    grant_workforce_capability("pos.preparation.dispatch.read")
    get "/api/v1/branches/#{branch.id}/orders/#{order.id}/preparation", headers: { "Cookie" => cookie }

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.fetch("data")).to eq(
      "type" => "preparation_dispatch",
      "id" => dispatch.id,
      "attributes" => {
        "id" => dispatch.id,
        "order_id" => order.id,
        "branch_id" => branch.id,
        "status" => "pending",
        "requested_at" => dispatch.requested_at.iso8601(6),
        "dispatched_at" => nil,
        "updated_at" => dispatch.updated_at.iso8601(6)
      }
    )
    expect(response.body).not_to include("lock_version", "idempotency", payment.id)
    expect(payment.reload.updated_at).to eq(now - 4.minutes)
    expect(dispatch.reload.updated_at).to eq(now - 3.minutes)
  end

  it "returns Owner-configured bank instructions without treating them as settlement evidence" do
    payment = Payments::Infrastructure::Persistence::PaymentRecord.create!(
      order_id: order.id,
      funding_status: "unpaid",
      attempt_activity: "idle",
      target_amount: 85_000,
      successful_amount: 0,
      refunded_amount: 0,
      currency_code: "VND",
      created_at: now - 5.minutes,
      updated_at: now - 4.minutes
    )
    original_encryption_key = ENV["AFTER_FOUR_BANK_BENEFICIARY_ENCRYPTION_KEY"]
    ENV["AFTER_FOUR_BANK_BENEFICIARY_ENCRYPTION_KEY"] = Base64.strict_encode64("b" * 32)
    PaymentComposition.beneficiary_configuration_administration.configure(
      brand_id: brand.id,
      branch_id: branch.id,
      owner_assignment_id: approver.id,
      bank_name: "Test Bank",
      account_holder: "TEST BENEFICIARY",
      account_number: "000011112222"
    )
    cookie = sign_in_owner
    grant_workforce_capability("pos.payments.read")

    get "/api/v1/branches/#{branch.id}/orders/#{order.id}/bank-transfer-instructions",
      headers: { "Cookie" => cookie }

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.fetch("data")).to eq(
      "type" => "bank_transfer_instructions",
      "id" => order.id,
      "attributes" => {
        "state" => "ready",
        "order_id" => order.id,
        "order_number" => "AF-READ-0001",
        "amount" => { "amount" => "85000", "currency" => "VND" },
        "transfer_reference" => "AF-READ-0001",
        "beneficiary" => {
          "bank_name" => "Test Bank",
          "account_holder" => "TEST BENEFICIARY",
          "account_number" => "000011112222"
        },
        "qr" => nil
      }
    )
    expect(payment.reload).to have_attributes(
      funding_status: "unpaid",
      successful_amount: 0,
      updated_at: now - 4.minutes
    )
    expect(response.body).not_to include("configuration_digest")
  ensure
    ENV["AFTER_FOUR_BANK_BENEFICIARY_ENCRYPTION_KEY"] = original_encryption_key
  end

  it "reports missing bank configuration without exposing invented beneficiary data" do
    Payments::Infrastructure::Persistence::PaymentRecord.create!(
      order_id: order.id,
      funding_status: "unpaid",
      attempt_activity: "idle",
      target_amount: 85_000,
      successful_amount: 0,
      refunded_amount: 0,
      currency_code: "VND"
    )
    cookie = sign_in_owner
    grant_workforce_capability("pos.payments.read")

    get "/api/v1/branches/#{branch.id}/orders/#{order.id}/bank-transfer-instructions",
      headers: { "Cookie" => cookie }

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.dig("data", "attributes")).to include(
      "state" => "configuration_required",
      "beneficiary" => nil,
      "qr" => nil
    )
  end

  it "does not substitute another read capability for Payment or Preparation authorization" do
    cookie = sign_in_owner
    grant_workforce_capability("pos.orders.read")

    get "/api/v1/branches/#{branch.id}/orders/#{order.id}/payment", headers: { "Cookie" => cookie }
    expect(response).to have_http_status(:not_found)
    expect(response.parsed_body.dig("error", "code")).to eq("resource_not_found")

    get "/api/v1/branches/#{branch.id}/orders/#{order.id}/preparation", headers: { "Cookie" => cookie }
    expect(response).to have_http_status(:not_found)
    expect(response.parsed_body.dig("error", "code")).to eq("resource_not_found")
  end

  it "conceals Payment and Preparation when the Order is outside the requested Branch" do
    other_branch = create(:branch_record, brand: brand)
    other_order = Orders::Infrastructure::Persistence::OrderRecord.create!(
      branch_id: other_branch.id,
      created_by_actor_id: owner.id,
      order_number: "AF-PROTECTED-OTHER-BRANCH",
      channel: "takeaway",
      status: "confirmed",
      total_amount: 95_000,
      currency_code: "VND",
      creation_idempotency_key: "protected-other-branch-fixture",
      creation_request_fingerprint: "f" * 64
    )
    other_payment = Payments::Infrastructure::Persistence::PaymentRecord.create!(
      order_id: other_order.id,
      funding_status: "fully_paid",
      attempt_activity: "idle",
      target_amount: 95_000,
      successful_amount: 95_000,
      refunded_amount: 0,
      currency_code: "VND",
      fully_settled_at: now - 1.minute
    )
    Preparation::Infrastructure::Persistence::DispatchRecord.create!(
      order_id: other_order.id,
      payment_id: other_payment.id,
      branch_id: other_branch.id,
      status: "pending",
      idempotency_key: "protected-other-dispatch-fixture",
      requested_at: now
    )
    cookie = sign_in_owner
    grant_workforce_capability("pos.payments.read")
    grant_workforce_capability("pos.preparation.dispatch.read")

    get "/api/v1/branches/#{branch.id}/orders/#{other_order.id}/payment", headers: { "Cookie" => cookie }
    expect(response).to have_http_status(:not_found)
    expect(response.parsed_body.dig("error", "code")).to eq("resource_not_found")

    get "/api/v1/branches/#{branch.id}/orders/#{other_order.id}/preparation", headers: { "Cookie" => cookie }
    expect(response).to have_http_status(:not_found)
    expect(response.parsed_body.dig("error", "code")).to eq("resource_not_found")
  end

  it "returns only the Branch's Brand-active Catalog without inventing commercial truth" do
    category = create(:category_record, brand_record: brand, position: 1)
    category.update!(lifecycle_status: "active")
    product = create(
      :product_record,
      category: category,
      lifecycle_status: "inactive",
      code: "FILTER_COFFEE",
      name: "Filter Coffee",
      description: "Brand-active catalog description"
    )
    variant = create(
      :product_variant_record,
      product: product,
      code: "FILTER_DEFAULT",
      name: "Default",
      is_default: true,
      customer_visible: true
    )
    variant.update!(lifecycle_status: "active")
    product.update!(lifecycle_status: "active")
    create(:product_record, category: category, lifecycle_status: "inactive", name: "Hidden Product")
    other_brand = create(:brand_record)
    other_category = create(:category_record, brand_record: other_brand)
    other_category.update!(lifecycle_status: "active")
    other_product = create(:product_record, category: other_category, lifecycle_status: "inactive")
    other_variant = create(
      :product_variant_record,
      product: other_product,
      is_default: true,
      customer_visible: true
    )
    other_variant.update!(lifecycle_status: "active")
    other_product.update!(lifecycle_status: "active")
    cookie = sign_in_owner
    grant_workforce_capability("pos.catalog.menu.read")

    get "/api/v1/branches/#{branch.id}/catalog",
      params: { page: { limit: 20 } },
      headers: { "Cookie" => cookie }

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.dig("data", "type")).to eq("brand_active_catalog")
    expect(response.parsed_body.dig("data", "id")).to eq(brand.id)
    expect(response.parsed_body.dig("data", "attributes", "brand_id")).to eq(brand.id)
    expect(response.parsed_body.dig("data", "attributes", "derived_from_branch_id")).to eq(branch.id)
    expect(response.parsed_body.dig("data", "attributes", "limitations")).to eq(
      "branch_assortment" => "not_established",
      "sellability" => "not_established",
      "stock_availability" => "not_established",
      "publication_status" => "not_established"
    )
    expect(response.parsed_body.dig("data", "attributes", "products")).to eq([
      {
        "id" => product.id,
        "category" => {
          "id" => category.id,
          "code" => category.code,
          "name" => category.name,
          "position" => 1
        },
        "code" => "FILTER_COFFEE",
        "name" => "Filter Coffee",
        "description" => "Brand-active catalog description",
        "variants" => [
          {
            "id" => variant.id,
            "code" => "FILTER_DEFAULT",
            "name" => "Default",
            "position" => 0,
            "default" => true,
            "customer_visible" => true
          }
        ],
        "pricing_status" => "price_unavailable"
      }
    ])
    expect(response.parsed_body.dig("meta", "page")).to eq(
      "limit" => 20,
      "next_cursor" => nil,
      "has_more" => false
    )
    product_payload = response.parsed_body.dig("data", "attributes", "products", 0)
    expect(product_payload.keys).not_to include("price", "stock", "sellable", "available", "published")
  end

  it "paginates the Brand-active Catalog with a scope-bound opaque cursor" do
    category = create(:category_record, brand_record: brand, position: 1)
    category.update!(lifecycle_status: "active")
    first = create_active_catalog_product(
      category: category,
      id: "11111111-1111-4111-8111-111111111111",
      code: "SAME_NAME_1",
      name: "Same Name"
    )
    second = create_active_catalog_product(
      category: category,
      id: "22222222-2222-4222-8222-222222222222",
      code: "SAME_NAME_2",
      name: "Same Name"
    )
    third = create_active_catalog_product(
      category: category,
      id: "33333333-3333-4333-8333-333333333333",
      code: "Z_LAST",
      name: "Z Last"
    )
    cookie = sign_in_owner
    grant_workforce_capability("pos.catalog.menu.read")

    get "/api/v1/branches/#{branch.id}/catalog",
      params: { page: { limit: 2 } },
      headers: { "Cookie" => cookie }

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.dig("data", "attributes", "products").map { |item| item.fetch("id") })
      .to eq([ first.id, second.id ])
    cursor = response.parsed_body.dig("meta", "page", "next_cursor")
    expect(cursor).to be_a(String)

    get "/api/v1/branches/#{branch.id}/catalog",
      params: { page: { limit: 2, after: cursor } },
      headers: { "Cookie" => cookie }
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.dig("data", "attributes", "products").map { |item| item.fetch("id") })
      .to eq([ third.id ])
    expect(response.parsed_body.dig("meta", "page", "next_cursor")).to be_nil

    other_branch = create(:branch_record, brand: brand)
    other_membership = create_permission_profile_membership(user: owner, branch: other_branch)
    grant_permission_profile_capability(
      membership: other_membership,
      capability: "pos.catalog.menu.read"
    )
    start_separate_brand_operational_browser
    other_cookie = sign_in_owner(membership: other_membership)
    get "/api/v1/branches/#{other_branch.id}/catalog",
      params: { page: { limit: 2, after: cursor } },
      headers: { "Cookie" => other_cookie }
    expect(response).to have_http_status(:bad_request)
    expect(response.parsed_body.dig("error", "code")).to eq("invalid_cursor")

    get "/api/v1/branches/#{branch.id}/catalog",
      params: { page: { limit: 2, after: cursor }, filter: { category_id: category.id } },
      headers: { "Cookie" => cookie }
    expect(response).to have_http_status(:bad_request)
    expect(response.parsed_body.dig("error", "code")).to eq("invalid_cursor")
  end

  it "requires the exact Catalog capability and rejects offset pagination" do
    cookie = sign_in_owner
    grant_workforce_capability("pos.orders.read")

    get "/api/v1/branches/#{branch.id}/catalog", headers: { "Cookie" => cookie }
    expect(response).to have_http_status(:not_found)
    expect(response.parsed_body.dig("error", "code")).to eq("resource_not_found")

    grant_workforce_capability("pos.catalog.menu.read")
    get "/api/v1/branches/#{branch.id}/catalog", headers: { "Cookie" => cookie }
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.dig("meta", "page", "limit")).to eq(25)

    get "/api/v1/branches/#{branch.id}/catalog", params: { offset: 0 }, headers: { "Cookie" => cookie }
    expect(response).to have_http_status(:bad_request)
    expect(response.parsed_body.dig("error", "code")).to eq("invalid_filter")
  end

  it "uses canonical safe errors for absent resources and invalid read parameters" do
    cookie = sign_in_owner
    grant_workforce_capability("pos.orders.read")
    grant_workforce_capability("pos.payments.read")
    grant_workforce_capability("pos.preparation.dispatch.read")

    get "/api/v1/branches/#{branch.id}/orders/#{SecureRandom.uuid}", headers: { "Cookie" => cookie }
    expect(response).to have_http_status(:not_found)
    expect(response.parsed_body.dig("error", "code")).to eq("resource_not_found")

    get "/api/v1/branches/not-a-uuid/orders/#{order.id}", headers: { "Cookie" => cookie }
    expect(response).to have_http_status(:not_found)
    expect(response.parsed_body.dig("error", "code")).to eq("resource_not_found")

    get "/api/v1/branches/#{branch.id}/orders/#{order.id}/payment", headers: { "Cookie" => cookie }
    expect(response).to have_http_status(:not_found)
    expect(response.parsed_body.dig("error", "code")).to eq("resource_not_found")

    get "/api/v1/branches/#{branch.id}/orders/#{order.id}/preparation", headers: { "Cookie" => cookie }
    expect(response).to have_http_status(:not_found)
    expect(response.parsed_body.dig("error", "code")).to eq("resource_not_found")

    get "/api/v1/branches/#{branch.id}/orders",
      params: { page: { limit: 101 }, filter: { status: "not-a-status" } },
      headers: { "Cookie" => cookie }
    expect(response).to have_http_status(:bad_request)
    expect(response.parsed_body.dig("error", "code")).to eq("invalid_filter")
    expect(response.body).not_to include("ActiveRecord", "PG::", "backtrace")
  end

  it "maps unavailable Application results but does not hide programming defects with a blanket rescue" do
    cookie = sign_in_owner
    grant_workforce_capability("pos.orders.read")
    failure = Orders::Application::Contracts::SafeFailureReference.new(
      "77777777-7777-4777-8777-777777777777"
    )
    unavailable = application_query_returning(
      Orders::Application::Contracts::GetOrderResult.unavailable(failure)
    )
    allow(OrderingComposition).to receive(:order_read_query).and_return(unavailable)

    get "/api/v1/branches/#{branch.id}/orders/#{order.id}", headers: { "Cookie" => cookie }

    expect(response).to have_http_status(:service_unavailable)
    expect(response.parsed_body.dig("error", "code")).to eq("service_unavailable")
    expect(response.parsed_body.dig("error", "retryable")).to be(true)

    unsafe_dependencies = [
      nil,
      application_query_returning(Object.new),
      application_query_raising(StandardError.new("secret SQL and stack"))
    ]
    unsafe_dependencies.each do |dependency|
      allow(OrderingComposition).to receive(:order_read_query).and_return(dependency)

      expect do
        get "/api/v1/branches/#{branch.id}/orders/#{order.id}", headers: { "Cookie" => cookie }
      end.to raise_error(StandardError)
    end
  end

  def sign_in_owner(membership: workforce_membership)
    post "/api/v1/auth/session",
      params: {
        brand_id: brand.id,
        username: owner.username,
        password: password
      },
      headers: { "Origin" => "http://localhost:5173" }
    expect(response).to have_http_status(:created)
    cookie = response.headers.fetch("Set-Cookie").split(";", 2).first
    csrf = response.parsed_body.dig("session", "csrf_token")
    select_permission_profile_branch(membership:, csrf_token: csrf, cookie:)
    cookie
  end

  def grant_workforce_capability(action_code, **)
    grant_permission_profile_capability(membership: workforce_membership, capability: action_code)
  end

  def expire_owner_session_by_idle_timeout!
    owner_session.update!(idle_expires_at: now - 1.second)
  end

  def at_owner_session_absolute_expiry
    Identity::Infrastructure::Persistence::AuthenticationSessionRecord
      .where(id: owner_session.id)
      .update_all(
        idle_expires_at: Arel.sql("clock_timestamp()"),
        absolute_expires_at: Arel.sql("clock_timestamp()")
      )
    yield
  end

  def expect_expired_session_rejected_without_authorization(cookie)
    expect(IdentityComposition).not_to receive(:business_authorization_use_case)

    get "/api/v1/branches/#{branch.id}/orders/#{order.id}", headers: { "Cookie" => cookie }

    expect(response).to have_http_status(:unauthorized)
    expect(response.parsed_body.dig("error", "code")).to eq("authentication_required")
    expect(response.parsed_body).not_to have_key("data")
    expect(response.body).not_to include(order.id, order.order_number)
    expect(controller.current_authorization_context).to be_nil
  end

  def owner_session
    Identity::Infrastructure::Persistence::AuthenticationSessionRecord.find_by!(user_id: owner.id)
  end

  def create_order(id:, order_number:, updated_at:)
    Orders::Infrastructure::Persistence::OrderRecord.create!(
      id: id,
      branch_id: branch.id,
      created_by_actor_id: owner.id,
      order_number: order_number,
      channel: "takeaway",
      status: "confirmed",
      total_amount: 85_000,
      currency_code: "VND",
      creation_idempotency_key: "#{order_number}-fixture",
      creation_request_fingerprint: "e" * 64,
      created_at: updated_at - 1.minute,
      updated_at: updated_at
    )
  end

  def create_active_catalog_product(category:, id:, code:, name:)
    product = create(
      :product_record,
      id: id,
      category: category,
      lifecycle_status: "inactive",
      code: code,
      name: name
    )
    variant = create(
      :product_variant_record,
      product: product,
      is_default: true,
      customer_visible: true
    )
    variant.update!(lifecycle_status: "active")
    product.update!(lifecycle_status: "active")
    product
  end

  def application_query_returning(result)
    Class.new do
      define_method(:initialize) { |value| @result = value }
      define_method(:call) { |**| @result }
    end.new(result)
  end

  def application_query_raising(error)
    Class.new do
      define_method(:initialize) { |value| @error = value }
      define_method(:call) { |**| raise @error }
    end.new(error)
  end
end
