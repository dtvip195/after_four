require "rails_helper"

RSpec.describe "POS Order operations API", type: :request do
  self.use_transactional_tests = false

  let(:brand) { create(:brand_record) }
  let(:branch) { create(:branch_record, brand: brand) }
  let(:approver) { create(:identity_user_record, brand_id: brand.id) }
  let(:password) { "correct horse battery staple" }
  let(:owner) do
    create(
      :identity_user_record,
      brand_id: brand.id,
      username: "pos-order-operations-owner",
      password: password,
      password_confirmation: password
    )
  end
  let(:now) { Time.now.utc.change(usec: 0) }
  let!(:workforce_membership) do
    create_permission_profile_membership(user: owner, branch:)
  end

  after do
    connection = ActiveRecord::Base.connection
    truncate_guards.each do |table, trigger|
      connection.execute("ALTER TABLE public.#{table} DISABLE TRIGGER #{trigger}")
    end
    connection.execute("TRUNCATE TABLE public.brands CASCADE")
  ensure
    truncate_guards.reverse_each do |table, trigger|
      connection&.execute("ALTER TABLE public.#{table} ENABLE TRIGGER #{trigger}")
    end
  end

  it "keeps two draft identities and item mutations independent" do
    variant = create_sellable_variant
    cookie, csrf = sign_in_owner
    %w[pos.orders.create pos.orders.update pos.orders.read].each { |capability| grant_workforce_capability(capability) }
    headers = mutation_headers(cookie, csrf)
    order_ids = %w[multi-draft-create-001 multi-draft-create-002].map do |key|
      post "/api/v1/branches/#{branch.id}/orders",
        params: { data: { channel: "takeaway", currency_code: "VND" } },
        headers: headers.merge("Idempotency-Key" => key), as: :json
      expect(response).to have_http_status(:created), response.body
      response.parsed_body.dig("data", "id")
    end
    expect(order_ids.uniq.size).to eq(2)

    post "/api/v1/branches/#{branch.id}/orders",
      params: { data: { channel: "takeaway", currency_code: "VND" } },
      headers: headers.merge("Idempotency-Key" => "multi-draft-create-001"), as: :json
    expect(response.parsed_body.dig("data", "id")).to eq(order_ids.first)

    post "/api/v1/branches/#{branch.id}/orders/#{order_ids.first}/items",
      params: { data: { variant_id: variant.id, selections: {}, quantity: 2, note: "test" } },
      headers: headers.merge("Idempotency-Key" => "multi-draft-item-001", "If-Match" => '"v0"'), as: :json
    expect(response).to have_http_status(:created), response.body
    expect(response.parsed_body.dig("data", "attributes", "items").size).to eq(1)

    get "/api/v1/branches/#{branch.id}/orders/#{order_ids.last}", headers: { "Cookie" => cookie }, as: :json
    expect(response).to have_http_status(:ok), response.body
    expect(response.parsed_body.dig("data", "attributes", "items")).to be_empty
  end

  it "aggregates repeated additions of one commercial line and preserves distinct notes" do
    variant = create_sellable_variant
    cookie, csrf = sign_in_owner
    %w[pos.orders.create pos.orders.update pos.orders.read].each { |capability| grant_workforce_capability(capability) }
    headers = mutation_headers(cookie, csrf)

    post "/api/v1/branches/#{branch.id}/orders",
      params: { data: { channel: "takeaway", currency_code: "VND" } },
      headers: headers.merge("Idempotency-Key" => "line-aggregation-order-create"), as: :json
    expect(response).to have_http_status(:created), response.body
    order_id = response.parsed_body.dig("data", "id")

    add_item = lambda do |key:, note:, version:, expected_status: :created|
      post "/api/v1/branches/#{branch.id}/orders/#{order_id}/items",
        params: { data: { variant_id: variant.id, selections: {}, quantity: 1, note: note } },
        headers: headers.merge("Idempotency-Key" => key, "If-Match" => %Q("v#{version}")), as: :json
      expect(response).to have_http_status(expected_status), response.body
      response.parsed_body
    end

    first = add_item.call(key: "line-aggregation-add-1", note: "ít đá", version: 0)
    second = add_item.call(key: "line-aggregation-add-2", note: "ít đá", version: 0)

    expect(second.dig("data", "attributes", "items").size).to eq(1)
    expect(second.dig("data", "attributes", "items", 0)).to include("quantity" => 2)
    expect(second.dig("data", "attributes", "total", "amount")).to eq("66000")
    expect(second.dig("data", "attributes", "items", 0, "id")).to eq(
      first.dig("data", "attributes", "items", 0, "id")
    )

    replay = add_item.call(key: "line-aggregation-add-2", note: "ít đá", version: 0, expected_status: :ok)
    expect(response.headers.fetch("Idempotent-Replayed")).to eq("true")
    expect(replay.dig("data", "attributes", "items").size).to eq(1)
    expect(replay.dig("data", "attributes", "items", 0, "quantity")).to eq(2)

    distinct = add_item.call(key: "line-aggregation-add-3", note: "nhiều đá", version: 2)
    expect(distinct.dig("data", "attributes", "items").size).to eq(2)
    expect(distinct.dig("data", "attributes", "items").map { |item| item.fetch("quantity") }).to contain_exactly(2, 1)
    expect(distinct.dig("data", "attributes", "total", "amount")).to eq("99000")
  end

  it "creates, edits, and confirms an Order using only server-derived commercial terms" do
    variant = create_sellable_variant
    cookie, csrf = sign_in_owner
    %w[pos.orders.create pos.orders.update pos.orders.confirm].each { |capability| grant_workforce_capability(capability) }
    headers = mutation_headers(cookie, csrf)

    post "/api/v1/branches/#{branch.id}/orders",
      params: { data: { channel: "takeaway", currency_code: "VND" } },
      headers: headers.merge("Idempotency-Key" => "order-create-request-001"),
      as: :json

    expect(response).to have_http_status(:created), response.body
    order_id = response.parsed_body.dig("data", "id")
    expect(response.parsed_body.dig("data", "attributes", "total", "amount")).to eq("0")
    expect(Payments::Infrastructure::Persistence::PaymentRecord.where(order_id: order_id)).to be_empty

    post "/api/v1/branches/#{branch.id}/orders/#{order_id}/items",
      params: { data: { variant_id: variant.id, selections: {}, quantity: 2, note: "less ice" } },
      headers: headers.merge(
        "Idempotency-Key" => "order-add-item-request-001",
        "If-Match" => '"v0"'
      ),
      as: :json

    expect(response).to have_http_status(:created), response.body
    expect(response.parsed_body.dig("data", "attributes", "total", "amount")).to eq("66000")
    item = response.parsed_body.dig("data", "attributes", "items", 0)
    expect(item).to include("quantity" => 2)
    expect(item.dig("unit_price", "amount")).to eq("33000")
    expect(item.dig("commercial_evidence", "publication_decision_reference")).to be_present

    post "/api/v1/branches/#{branch.id}/orders/#{order_id}/pricing",
      params: {},
      headers: headers.merge(
        "Idempotency-Key" => "order-reprice-request-001",
        "If-Match" => '"v1"'
      ),
      as: :json

    expect(response).to have_http_status(:ok), response.body
    expect(response.parsed_body.dig("meta", "changed_item_ids")).to eq([])

    post "/api/v1/branches/#{branch.id}/orders/#{order_id}/confirmations",
      params: {},
      headers: headers.merge(
        "Idempotency-Key" => "order-confirm-request-001",
        "If-Match" => '"v2"'
      ),
      as: :json

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.dig("data", "attributes", "status")).to eq("confirmed")
    expect(response.parsed_body.dig("data", "attributes", "items", 0, "confirmed_at")).to be_present
    payment = Payments::Infrastructure::Persistence::PaymentRecord.find_by!(order_id: order_id)
    expect(payment).to have_attributes(target_amount: 66_000, currency_code: "VND")
    expect(response.parsed_body.dig("meta", "payment_reference")).to eq(payment.id)

    audit_events = Platform::AuditEvidence::Infrastructure::Persistence::BrandEventRecord
      .where(brand_id: brand.id, target_id: order_id)
      .order(:occurred_at)
    expect(audit_events.pluck(:producer_key).uniq).to eq([ "orders.pos_operations" ])
    expect(audit_events.pluck(:event_version).uniq).to eq([ 1 ])
    expect(audit_events.pluck(:event_type)).to contain_exactly(
      "orders.order.created",
      "orders.order.item_added",
      "orders.order.draft_repriced",
      "orders.order.confirmed"
    )
    expect(audit_events).to all(have_attributes(
      actor_user_id: owner.id,
      actor_session_id: be_present,
      correlation_id: be_present,
      outcome: "succeeded"
    ))
  end

  it "accepts an authenticated mobile bearer mutation without browser origin or CSRF proofs" do
    post "/api/v1/mobile/session",
      params: { brand_id: brand.id, username: owner.username, password: password },
      as: :json
    expect(response).to have_http_status(:created)
    token = response.parsed_body.dig("session", "token")
    select_permission_profile_branch_with_bearer(membership: workforce_membership, token:)
    grant_workforce_capability("pos.orders.create")

    post "/api/v1/branches/#{branch.id}/orders",
      params: { data: { channel: "takeaway", currency_code: "VND" } },
      headers: {
        "Authorization" => "Bearer #{token}",
        "Idempotency-Key" => "mobile-order-create-request-001"
      },
      as: :json

    expect(response).to have_http_status(:created), response.body
    expect(response.parsed_body.dig("data", "attributes", "channel")).to eq("takeaway")
  end

  it "replays a committed mobile Order after the first response is lost without creating a duplicate" do
    post "/api/v1/mobile/session",
      params: { brand_id: brand.id, username: owner.username, password: password },
      as: :json
    token = response.parsed_body.dig("session", "token")
    select_permission_profile_branch_with_bearer(membership: workforce_membership, token:)
    grant_workforce_capability("pos.orders.create")
    headers = {
      "Authorization" => "Bearer #{token}",
      "Idempotency-Key" => "mobile-order-lost-response-001"
    }
    payload = { data: { channel: "takeaway", currency_code: "VND" } }

    post "/api/v1/branches/#{branch.id}/orders", params: payload, headers: headers, as: :json
    expect(response).to have_http_status(:created), response.body
    committed_order_id = response.parsed_body.dig("data", "id")
    # Model a process restart after commit: the first representation is intentionally ignored,
    # and only the durable mobile key plus identical payload are retried.
    post "/api/v1/branches/#{branch.id}/orders", params: payload, headers: headers, as: :json

    expect(response).to have_http_status(:ok), response.body
    expect(response.headers.fetch("Idempotent-Replayed")).to eq("true")
    expect(response.parsed_body.dig("data", "id")).to eq(committed_order_id)
    expect(Orders::Infrastructure::Persistence::OrderRecord
      .where(branch_id: branch.id, creation_idempotency_key: headers.fetch("Idempotency-Key")).count).to eq(1)
  end

  it "reconciles a lost mobile Order response from its authoritative receipt without replay" do
    post "/api/v1/mobile/session",
      params: { brand_id: brand.id, username: owner.username, password: password },
      as: :json
    token = response.parsed_body.dig("session", "token")
    session_id = response.parsed_body.dig("session", "id")
    select_permission_profile_branch_with_bearer(membership: workforce_membership, token:)
    grant_workforce_capability("pos.orders.create")
    grant_workforce_capability("pos.catalog.menu.read")
    idempotency_key = "mobile-order-reconcile-001"
    authorization = { "Authorization" => "Bearer #{token}" }

    post "/api/v1/branches/#{branch.id}/orders",
      params: { data: { channel: "takeaway", currency_code: "VND" } },
      headers: authorization.merge("Idempotency-Key" => idempotency_key),
      as: :json
    expect(response).to have_http_status(:created), response.body
    committed_order_id = response.parsed_body.dig("data", "id")
    persisted_session = Identity::Infrastructure::Persistence::AuthenticationSessionRecord.find(session_id)
    renewal_attributes = %w[last_seen_at idle_expires_at lock_version updated_at]
    before_reconciliation = persisted_session.attributes.slice(*renewal_attributes)

    post "/api/v1/branches/#{branch.id}/mobile-command-reconciliations",
      params: { data: { commands: [ {
        intent_id: "intent-lost-order-1",
        operation: "order.create",
        target: { kind: "branch", branch_id: branch.id },
        idempotency_key: idempotency_key
      } ] } },
      headers: authorization,
      as: :json

    expect(response).to have_http_status(:ok), response.body
    expect(persisted_session.reload.attributes.slice(*renewal_attributes)).to eq(before_reconciliation)
    result = response.parsed_body.fetch("data").first
    expect(result).to include("type" => "mobile_command_reconciliation", "id" => "intent-lost-order-1")
    expect(result.fetch("attributes")).to include(
      "outcome" => "committed",
      "resource" => { "type" => "order", "id" => committed_order_id, "version" => 0 }
    )
    expect(response.body).not_to include(idempotency_key)
    expect(Orders::Infrastructure::Persistence::OrderRecord.where(
      branch_id: branch.id, creation_idempotency_key: idempotency_key
    ).count).to eq(1)

    post "/api/v1/branches/#{branch.id}/mobile-command-reconciliations",
      params: { data: { commands: [ {
        intent_id: "intent-not-observed",
        operation: "order.create",
        target: { kind: "branch", branch_id: branch.id },
        idempotency_key: "mobile-order-not-observed"
      } ] } },
      headers: authorization,
      as: :json
    expect(response.parsed_body.dig("data", 0, "attributes", "outcome")).to eq("unknown")
  end

  it "does not let menu-read authority reconcile an Order command" do
    post "/api/v1/mobile/session",
      params: { brand_id: brand.id, username: owner.username, password: password },
      as: :json
    token = response.parsed_body.dig("session", "token")
    select_permission_profile_branch_with_bearer(membership: workforce_membership, token:)
    grant_workforce_capability("pos.catalog.menu.read")

    post "/api/v1/branches/#{branch.id}/mobile-command-reconciliations",
      params: { data: { commands: [ {
        intent_id: "intent-menu-authority-denied",
        operation: "order.create",
        target: { kind: "branch", branch_id: branch.id },
        idempotency_key: "mobile-order-menu-authority-denied"
      } ] } },
      headers: { "Authorization" => "Bearer #{token}" },
      as: :json

    expect(response).to have_http_status(:not_found), response.body
    expect(response.parsed_body.dig("error", "code")).to eq("resource_not_found")
  end

  it "rejects client prices, missing mutation proofs, and another Brand Branch" do
    cookie, csrf = sign_in_owner
    grant_workforce_capability("pos.orders.create")
    headers = mutation_headers(cookie, csrf)

    post "/api/v1/branches/#{branch.id}/orders",
      params: { data: { channel: "takeaway", currency_code: "VND", total_amount: "1" } },
      headers: headers.merge("Idempotency-Key" => "order-create-client-price"),
      as: :json
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.parsed_body.dig("error", "code")).to eq("invalid_request")

    post "/api/v1/branches/#{branch.id}/orders",
      params: {
        data: {
          channel: "takeaway",
          actor_id: SecureRandom.uuid,
          brand_id: brand.id,
          capability: "pos.orders.create"
        }
      },
      headers: headers.merge("Idempotency-Key" => "order-create-client-provenance"),
      as: :json
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.parsed_body.dig("error", "code")).to eq("invalid_request")

    post "/api/v1/branches/#{branch.id}/orders",
      params: { data: { channel: "takeaway" } },
      headers: { "Cookie" => cookie },
      as: :json
    expect(response).to have_http_status(:unprocessable_content)

    other_branch = create(:branch_record)
    post "/api/v1/branches/#{other_branch.id}/orders",
      params: { data: { channel: "takeaway" } },
      headers: headers.merge("Idempotency-Key" => "order-create-other-branch"),
      as: :json
    expect(response).to have_http_status(:not_found)
  end

  it "returns structured validation errors for missing fields and non-integer quantities" do
    variant = create_sellable_variant
    cookie, csrf = sign_in_owner
    %w[pos.orders.create pos.orders.update].each { |capability| grant_workforce_capability(capability) }
    headers = mutation_headers(cookie, csrf)

    post "/api/v1/branches/#{branch.id}/orders",
      params: { data: {} },
      headers: headers.merge("Idempotency-Key" => "missing-order-channel-001"),
      as: :json
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.parsed_body.dig("error", "code")).to eq("invalid_request")

    post "/api/v1/branches/#{branch.id}/orders",
      params: { data: { channel: "takeaway" } },
      headers: headers.merge("Idempotency-Key" => "quantity-validation-order"),
      as: :json
    order_id = response.parsed_body.dig("data", "id")

    [
      { quantity: 1 },
      { variant_id: variant.id }
    ].each_with_index do |data, index|
      post "/api/v1/branches/#{branch.id}/orders/#{order_id}/items",
        params: { data: data },
        headers: headers.merge(
          "Idempotency-Key" => "missing-item-member-#{index}",
          "If-Match" => '"v0"'
        ),
        as: :json
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body.dig("error", "code")).to eq("invalid_request")
    end

    [ nil, 1.0, 1.9, "1", true, 0, -1, 100 ].each_with_index do |quantity, index|
      post "/api/v1/branches/#{branch.id}/orders/#{order_id}/items",
        params: { data: { variant_id: variant.id, selections: {}, quantity: quantity } },
        headers: headers.merge(
          "Idempotency-Key" => "invalid-api-quantity-#{index}",
          "If-Match" => '"v0"'
        ),
        as: :json
      expect(response).to have_http_status(:unprocessable_content), response.body
      expect(response.parsed_body.dig("error", "code")).to eq("invalid_request").or eq("invalid_quantity")
    end
  end

  it "keeps an optional dine-in table reference across reloads and records attributable corrections" do
    cookie, csrf = sign_in_owner
    %w[pos.orders.create pos.orders.update pos.orders.read].each { |capability| grant_workforce_capability(capability) }
    headers = mutation_headers(cookie, csrf)

    post "/api/v1/branches/#{branch.id}/orders",
      params: { data: { channel: "dine_in", table_reference: "  Bàn   12  " } },
      headers: headers.merge("Idempotency-Key" => "stage-c-table-order-create-0001"),
      as: :json
    expect(response).to have_http_status(:created), response.body
    order_id = response.parsed_body.dig("data", "id")
    expect(response.parsed_body.dig("data", "attributes", "table_reference")).to eq("Bàn 12")

    correction_headers = headers.merge(
      "Idempotency-Key" => "stage-c-table-correction-0001",
      "If-Match" => %Q("v0")
    )
    post "/api/v1/branches/#{branch.id}/orders/#{order_id}/table-reference-changes",
      params: { data: { table_reference: "Sân 2", reason: "Khách chuyển chỗ" } },
      headers: correction_headers,
      as: :json
    expect(response).to have_http_status(:ok), response.body
    expect(response.parsed_body.dig("data", "attributes", "table_reference")).to eq("Sân 2")

    post "/api/v1/branches/#{branch.id}/orders/#{order_id}/table-reference-changes",
      params: { data: { table_reference: "Sân 2", reason: "Khách chuyển chỗ" } },
      headers: correction_headers,
      as: :json
    expect(response).to have_http_status(:ok), response.body
    expect(response.headers.fetch("Idempotent-Replayed")).to eq("true")

    post "/api/v1/branches/#{branch.id}/orders/#{order_id}/table-reference-changes",
      params: { data: { table_reference: "Sân 2", reason: "Lý do khác" } },
      headers: correction_headers,
      as: :json
    expect(response).to have_http_status(:conflict), response.body
    expect(response.parsed_body.dig("error", "code")).to eq("idempotency_conflict")
    expect(Orders::Infrastructure::Persistence::OrderTableReferenceChangeRecord
      .where(order_id: order_id).pluck(:previous_reference, :new_reference, :reason))
      .to eq([ [ "Bàn 12", "Sân 2", "Khách chuyển chỗ" ] ])

    get "/api/v1/branches/#{branch.id}/orders/#{order_id}", headers: { "Cookie" => cookie }
    expect(response).to have_http_status(:ok), response.body
    expect(response.parsed_body.dig("data", "attributes", "table_reference")).to eq("Sân 2")

    post "/api/v1/branches/#{branch.id}/orders",
      params: { data: { channel: "dine_in" } },
      headers: headers.merge("Idempotency-Key" => "stage-c-no-table-order-0001"),
      as: :json
    expect(response).to have_http_status(:created), response.body
    expect(response.parsed_body.dig("data", "attributes", "table_reference")).to be_nil

    post "/api/v1/branches/#{branch.id}/orders",
      params: { data: { channel: "takeaway", table_reference: "Bàn 9" } },
      headers: headers.merge("Idempotency-Key" => "stage-c-takeaway-table-invalid-0001"),
      as: :json
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.parsed_body.dig("error", "code")).to eq("invalid_table_reference")
  end

  private

  def sign_in_owner
    post "/api/v1/auth/session",
      params: { brand_id: brand.id, username: owner.username, password: password },
      headers: { "Origin" => "http://localhost:5173" }
    expect(response).to have_http_status(:created)
    cookie = session_cookie_from(response)
    csrf = response.parsed_body.dig("session", "csrf_token")
    select_permission_profile_branch(membership: workforce_membership, csrf_token: csrf, cookie:)
    [ cookie, csrf ]
  end

  def grant_workforce_capability(action_code)
    grant_permission_profile_capability(membership: workforce_membership, capability: action_code)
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
    product = create(:product_record, category: category, name: "Cold Brew")
    variant = create(:product_variant_record, product: product, name: "Regular", customer_visible: true)
    Catalog::Infrastructure::Persistence::ProductRecord.transaction do
      category.update!(lifecycle_status: "active")
      variant.update!(lifecycle_status: "active", is_default: true)
      product.update!(lifecycle_status: "active")
    end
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
      brand_id: brand.id,
      branch_id: branch.id,
      publication_status: "published",
      published_at: now - 30.minutes,
      publication_revision: 1
    )
    variant
  end

  def truncate_guards
    [
      %w[audit_events audit_events_reject_truncate],
      %w[bank_transfer_beneficiary_configurations bank_beneficiary_configurations_reject_truncate],
      %w[employee_branch_assignments employee_branch_assignments_reject_truncate],
      %w[employees employees_reject_truncate],
      %w[brand_audit_events brand_audit_events_reject_truncate],
      %w[platform_administration_events platform_administration_events_reject_truncate],
      %w[user_employee_links user_employee_links_reject_truncate]
    ] + immutable_authority_truncate_guards
  end
end
