require "rails_helper"

RSpec.describe "POS Preparation Ticket read API", type: :request do
  let(:brand) { create(:brand_record) }
  let(:branch) { create(:branch_record, brand: brand) }
  let(:approver) { create(:identity_user_record, brand_id: brand.id) }
  let(:password) { "correct horse battery staple" }
  let(:owner) do
    create(
      :identity_user_record,
      brand_id: brand.id,
      username: "preparation-read-owner",
      password: password,
      password_confirmation: password
    )
  end
  let(:now) { Time.now.utc.change(usec: 0) }
  let!(:workforce_membership) do
    create_permission_profile_membership(user: owner, branch:)
  end
  let!(:first_ticket) do
    create_preparation_ticket(
      id: "11111111-1111-4111-8111-111111111111",
      order_number: "AF-PREP-READ-1",
      created_at: now - 10.minutes
    )
  end
  let!(:second_ticket) do
    create_preparation_ticket(
      id: "22222222-2222-4222-8222-222222222222",
      order_number: "AF-PREP-READ-2",
      created_at: now - 10.minutes
    )
  end
  let!(:third_ticket) do
    create_preparation_ticket(
      id: "33333333-3333-4333-8333-333333333333",
      order_number: "AF-PREP-READ-3",
      created_at: now - 5.minutes
    )
  end

  it "requires an authenticated Session and the exact Preparation work read capability" do
    get "/api/v1/branches/#{branch.id}/preparation-tickets"
    expect(response).to have_http_status(:unauthorized)
    expect(response.parsed_body.dig("error", "code")).to eq("authentication_required")

    cookie = sign_in_owner
    grant_workforce_capability("pos.preparation.dispatch.read")
    get "/api/v1/branches/#{branch.id}/preparation-tickets", headers: { "Cookie" => cookie }
    expect(response).to have_http_status(:not_found)

    grant_workforce_capability("pos.preparation.work.read")
    get "/api/v1/branches/#{branch.id}/preparation-tickets", headers: { "Cookie" => cookie }
    expect(response).to have_http_status(:ok)
  end

  it "applies the trusted Order business-day scope to Ticket, Handoff and command paths" do
    previous_ticket = create_preparation_ticket(
      id: "44444444-4444-4444-8444-444444444444",
      order_number: "AF-PREP-PREVIOUS-DAY",
      created_at: now - 2.days
    )
    previous_item = previous_ticket.preparation_item_records.first
    cookie = sign_in_owner
    %w[
      pos.preparation.work.read
      pos.preparation.work.execute
      pos.preparation.handoff.read
      pos.preparation.handoff.execute
    ].each { |capability| grant_workforce_capability(capability) }

    get "/api/v1/branches/#{branch.id}/preparation-tickets", headers: { "Cookie" => cookie }
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.fetch("data").map { |resource| resource.fetch("id") })
      .not_to include(previous_ticket.id)

    get "/api/v1/branches/#{branch.id}/preparation-tickets/#{previous_ticket.id}",
      headers: { "Cookie" => cookie }
    expect(response).to have_http_status(:not_found)

    post "/api/v1/branches/#{branch.id}/preparation-tickets/#{previous_ticket.id}/items/#{previous_item.id}/starts",
      params: { data: {} },
      headers: mutation_headers(
        cookie,
        idempotency_key: "previous-day-preparation-start",
        etag: %Q("v0")
      ),
      as: :json
    expect(response).to have_http_status(:not_found)
    expect(previous_item.reload.status).to eq("queued")

    complete_ticket!(previous_ticket)
    get "/api/v1/branches/#{branch.id}/preparation-handoffs", headers: { "Cookie" => cookie }
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.fetch("data").map { |resource| resource.dig("attributes", "order_id") })
      .not_to include(previous_ticket.order_id)

    post "/api/v1/branches/#{branch.id}/preparation-tickets/#{previous_ticket.id}/readiness-confirmations",
      params: { data: {} },
      headers: mutation_headers(
        cookie,
        idempotency_key: "previous-day-handoff-ready",
        etag: %Q("v3")
      ),
      as: :json
    expect(response).to have_http_status(:not_found)

    grant_workforce_capability("pos.orders.history.read")
    get "/api/v1/branches/#{branch.id}/preparation-tickets/#{previous_ticket.id}",
      headers: { "Cookie" => cookie }
    expect(response).to have_http_status(:ok)

    get "/api/v1/branches/#{branch.id}/preparation-handoffs", headers: { "Cookie" => cookie }
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.fetch("data").map { |resource| resource.dig("attributes", "order_id") })
      .to include(previous_ticket.order_id)
  end

  it "lists only Branch Tickets oldest-first with stable encrypted keyset pagination" do
    cookie = sign_in_owner
    grant_workforce_capability("pos.preparation.work.read")

    get "/api/v1/branches/#{branch.id}/preparation-tickets",
      params: { page: { limit: 2 }, filter: { status: "QUEUED" } },
      headers: { "Cookie" => cookie }

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.fetch("data").map { |resource| resource.fetch("id") })
      .to eq([ first_ticket.id, second_ticket.id ])
    expect(response.parsed_body.dig("data", 0, "attributes")).to include(
      "branch_id" => branch.id,
      "status" => "queued",
      "item_count" => 1,
      "completed_item_count" => 0,
      "version" => 0
    )
    cursor = response.parsed_body.dig("meta", "page", "next_cursor")
    expect(cursor).to be_a(String)
    expect(cursor).not_to include(branch.id, second_ticket.id)

    get "/api/v1/branches/#{branch.id}/preparation-tickets",
      params: { page: { limit: 2, after: cursor }, filter: { status: "queued" } },
      headers: { "Cookie" => cookie }

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.fetch("data").map { |resource| resource.fetch("id") })
      .to eq([ third_ticket.id ])
    expect(response.parsed_body.dig("meta", "page")).to eq(
      "limit" => 2,
      "next_cursor" => nil,
      "has_more" => false
    )
  end

  it "fails closed when cancellation is attempted after work enters Preparation" do
    cookie = sign_in_owner
    grant_workforce_capability("pos.orders.cancel")

    post "/api/v1/branches/#{branch.id}/orders/#{first_ticket.order_id}/cancellations",
      params: { data: { reason: "Customer cancelled before preparation started" } },
      headers: mutation_headers(
        cookie,
        idempotency_key: "preparation-kds-cancellation-fence",
        etag: %Q("v0")
      ),
      as: :json
    expect(response).to have_http_status(:conflict), response.body
    expect(response.parsed_body.dig("error", "code")).to eq("preparation_recovery_required")
    expect(
      Preparation::Infrastructure::Persistence::CancellationFenceRecord.find_by(
        order_id: first_ticket.order_id
      )
    ).to be_nil
    expect(first_ticket.reload.status).to eq("queued")
    expect(first_ticket.preparation_item_records.first.reload.status).to eq("queued")
  end

  it "returns immutable instructions, lifecycle state, and a version ETag from an allowlisted DTO" do
    cookie = sign_in_owner
    grant_workforce_capability("pos.preparation.work.read")

    get "/api/v1/branches/#{branch.id}/preparation-tickets/#{first_ticket.id}",
      headers: { "Cookie" => cookie }

    expect(response).to have_http_status(:ok)
    expect(response.headers.fetch("ETag")).to eq(%Q("v0"))
    attributes = response.parsed_body.dig("data", "attributes")
    expect(attributes).to include(
      "branch_id" => branch.id,
      "order_id" => first_ticket.order_id,
      "order_number" => "AF-PREP-READ-1",
      "status" => "queued",
      "version" => 0
    )
    expect(attributes.fetch("items")).to contain_exactly(
      include(
        "product_name" => "Cold Brew",
        "variant_name" => "Regular",
        "modifiers" => [ { "name" => "No ice" } ],
        "quantity" => 2,
        "note" => "Mang đi",
        "status" => "queued"
      )
    )
    expect(response.body).not_to include(
      "source_snapshot_fingerprint",
      "source_order_item_id",
      "source_price_version_id",
      "source_publication_decision_reference",
      "source_quote_evidence_fingerprint",
      "completed_by_actor_id",
      "lock_version"
    )
  end

  it "rejects tampered and cross-scope cursor replay without disclosing queue state" do
    cookie = sign_in_owner
    grant_workforce_capability("pos.preparation.work.read")
    get "/api/v1/branches/#{branch.id}/preparation-tickets",
      params: { page: { limit: 1 }, filter: { status: "queued" } },
      headers: { "Cookie" => cookie }
    cursor = response.parsed_body.dig("meta", "page", "next_cursor")

    tampered = cursor.sub(/\A./) { |character| character == "A" ? "B" : "A" }
    get "/api/v1/branches/#{branch.id}/preparation-tickets",
      params: { page: { limit: 1, after: tampered }, filter: { status: "queued" } },
      headers: { "Cookie" => cookie }
    expect(response).to have_http_status(:bad_request)
    expect(response.parsed_body.dig("error", "code")).to eq("invalid_cursor")

    other_branch = create(:branch_record, brand: brand)
    get "/api/v1/branches/#{other_branch.id}/preparation-tickets",
      params: { page: { limit: 1, after: cursor }, filter: { status: "queued" } },
      headers: { "Cookie" => cookie }
    expect(response).to have_http_status(:not_found)
    expect(response.body).not_to include(first_ticket.id, second_ticket.id, third_ticket.id)

    get "/api/v1/branches/#{branch.id}/preparation-tickets",
      params: { page: { limit: 1, after: cursor }, filter: { status: "completed" } },
      headers: { "Cookie" => cookie }
    expect(response).to have_http_status(:bad_request)
    expect(response.parsed_body.dig("error", "code")).to eq("invalid_cursor")
  end

  it "conceals cross-Branch and cross-Brand Tickets and rejects unsupported filters" do
    cookie = sign_in_owner
    grant_workforce_capability("pos.preparation.work.read")
    other_branch = create(:branch_record, brand: brand)

    get "/api/v1/branches/#{other_branch.id}/preparation-tickets/#{first_ticket.id}",
      headers: { "Cookie" => cookie }
    expect(response).to have_http_status(:not_found)
    expect(response.parsed_body.dig("error", "code")).to eq("resource_not_found")

    other_brand = create(:brand_record)
    foreign_branch = create(:branch_record, brand: other_brand)
    get "/api/v1/branches/#{foreign_branch.id}/preparation-tickets/#{first_ticket.id}",
      headers: { "Cookie" => cookie }
    expect(response).to have_http_status(:not_found)
    expect(response.parsed_body.dig("error", "code")).to eq("resource_not_found")

    [
      { offset: 0 },
      { page: 1 },
      { page: { limit: 101 } },
      { filter: { status: "unknown" } },
      { filter: { other: "queued" } }
    ].each do |invalid_params|
      get "/api/v1/branches/#{branch.id}/preparation-tickets",
        params: invalid_params,
        headers: { "Cookie" => cookie }
      expect(response).to have_http_status(:bad_request)
      expect(response.parsed_body.dig("error", "code")).to eq("invalid_filter")
    end
  end

  it "maps explicit unavailable results and does not hide programming defects" do
    cookie = sign_in_owner
    grant_workforce_capability("pos.preparation.work.read")
    failure = Preparation::Application::Contracts::SafeFailureReference.new(SecureRandom.uuid)
    unavailable = application_query_returning(
      Preparation::Application::Contracts::GetPreparationTicketResult.unavailable(failure)
    )
    allow(PreparationComposition).to receive(:preparation_ticket_query).and_return(unavailable)

    get "/api/v1/branches/#{branch.id}/preparation-tickets/#{first_ticket.id}",
      headers: { "Cookie" => cookie }
    expect(response).to have_http_status(:service_unavailable)
    expect(response.parsed_body.dig("error", "code")).to eq("service_unavailable")
    expect(response.parsed_body.dig("error", "retryable")).to be(true)

    allow(PreparationComposition).to receive(:preparation_ticket_query).and_return(nil)
    expect do
      get "/api/v1/branches/#{branch.id}/preparation-tickets/#{first_ticket.id}",
        headers: { "Cookie" => cookie }
    end.to raise_error(NoMethodError)
  end

  it "starts and completes an Item, then explicitly completes its Ticket with canonical human Audit" do
    cookie = sign_in_owner
    grant_workforce_capability("pos.preparation.work.execute")
    item = first_ticket.preparation_item_records.first
    payment = Payments::Infrastructure::Persistence::PaymentRecord.find_by!(order_id: first_ticket.order_id)
    payment_updated_at = payment.updated_at

    post "/api/v1/branches/#{branch.id}/preparation-tickets/#{first_ticket.id}/items/#{item.id}/starts",
      params: {},
      headers: mutation_headers(
        cookie,
        idempotency_key: "preparation-item-start-request-001",
        etag: %Q("v0")
      ),
      as: :json

    expect(response).to have_http_status(:ok), response.body
    expect(response.headers.fetch("ETag")).to eq(%Q("v1"))
    expect(response.headers.fetch("Idempotent-Replayed")).to eq("false")
    expect(response.parsed_body.dig("data", "attributes", "status")).to eq("in_progress")
    expect(response.parsed_body.dig("data", "attributes", "items", 0, "status")).to eq("in_progress")

    post "/api/v1/branches/#{branch.id}/preparation-tickets/#{first_ticket.id}/items/#{item.id}/starts",
      params: {},
      headers: mutation_headers(
        cookie,
        idempotency_key: "preparation-item-start-request-001",
        etag: %Q("v0")
      ),
      as: :json
    expect(response).to have_http_status(:ok)
    expect(response.headers.fetch("Idempotent-Replayed")).to eq("true")
    expect(response.headers.fetch("ETag")).to eq(%Q("v1"))

    post "/api/v1/branches/#{branch.id}/preparation-tickets/#{first_ticket.id}/items/#{item.id}/completions",
      params: {},
      headers: mutation_headers(
        cookie,
        idempotency_key: "preparation-item-complete-request-001",
        etag: %Q("v1")
      ),
      as: :json
    expect(response).to have_http_status(:ok), response.body
    expect(response.parsed_body.dig("data", "attributes", "status")).to eq("in_progress")
    expect(response.parsed_body.dig("data", "attributes", "items", 0, "status")).to eq("completed")

    post "/api/v1/branches/#{branch.id}/preparation-tickets/#{second_ticket.id}/completions",
      params: {},
      headers: mutation_headers(
        cookie,
        idempotency_key: "preparation-incomplete-ticket-request",
        etag: %Q("v0")
      ),
      as: :json
    expect(response).to have_http_status(:conflict)
    expect(response.parsed_body.dig("error", "code")).to eq("preparation_items_incomplete")

    post "/api/v1/branches/#{branch.id}/preparation-tickets/#{first_ticket.id}/completions",
      params: {},
      headers: mutation_headers(
        cookie,
        idempotency_key: "preparation-ticket-complete-request-001",
        etag: %Q("v2")
      ),
      as: :json
    expect(response).to have_http_status(:ok), response.body
    expect(response.headers.fetch("ETag")).to eq(%Q("v3"))
    expect(response.parsed_body.dig("data", "attributes", "status")).to eq("completed")

    expect(first_ticket.reload).to have_attributes(status: "completed", lock_version: 3)
    expect(item.reload).to have_attributes(status: "completed")
    expect(Preparation::Infrastructure::Persistence::PreparationExecutionReceiptRecord
      .where(preparation_ticket_id: first_ticket.id).count).to eq(3)
    events = Platform::AuditEvidence::Infrastructure::Persistence::BrandEventRecord
      .where(producer_key: "preparation.pos_operations", brand_id: brand.id)
      .order(:occurred_at)
    expect(events.pluck(:event_type)).to contain_exactly(
      "preparation.item.started",
      "preparation.item.completed",
      "preparation.ticket.completed"
    )
    expect(events).to all(have_attributes(
      actor_user_id: owner.id,
      actor_session_id: be_present,
      correlation_id: be_present,
      outcome: "succeeded"
    ))
    expect(events.map { |event| event.metadata.fetch("capability") }.uniq)
      .to eq([ "pos.preparation.work.execute" ])
    expect(payment.reload.updated_at).to eq(payment_updated_at)
  end

  it "rejects missing mutation proofs, client provenance, stale versions, conflicts, and wrong scope" do
    cookie = sign_in_owner
    item = first_ticket.preparation_item_records.first
    grant_workforce_capability("pos.preparation.work.read")
    path = "/api/v1/branches/#{branch.id}/preparation-tickets/#{first_ticket.id}/items/#{item.id}/starts"

    post path,
      params: {},
      headers: mutation_headers(
        cookie,
        idempotency_key: "preparation-wrong-capability",
        etag: %Q("v0")
      ),
      as: :json
    expect(response).to have_http_status(:not_found)

    grant_workforce_capability("pos.preparation.work.execute")
    post path, params: {}, headers: { "Cookie" => cookie }, as: :json
    expect(response).to have_http_status(:unprocessable_content)

    post path,
      params: { data: { actor_id: approver.id, capability: "pos.preparation.work.execute" } },
      headers: mutation_headers(
        cookie,
        idempotency_key: "preparation-client-provenance",
        etag: %Q("v0")
      ),
      as: :json
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.parsed_body.dig("error", "code")).to eq("invalid_request")

    post path,
      params: {},
      headers: mutation_headers(
        cookie,
        idempotency_key: "preparation-valid-start-key",
        etag: %Q("v0")
      ),
      as: :json
    expect(response).to have_http_status(:ok), response.body

    post path,
      params: {},
      headers: mutation_headers(
        cookie,
        idempotency_key: "preparation-valid-start-key",
        etag: %Q("v1")
      ),
      as: :json
    expect(response).to have_http_status(:conflict)
    expect(response.parsed_body.dig("error", "code")).to eq("idempotency_conflict")

    post path,
      params: {},
      headers: mutation_headers(
        cookie,
        idempotency_key: "preparation-stale-version-key",
        etag: %Q("v0")
      ),
      as: :json
    expect(response).to have_http_status(:conflict)
    expect(response.parsed_body.dig("error", "code")).to eq("concurrent_modification")

    other_branch = create(:branch_record, brand: brand)
    wrong_scope_path = "/api/v1/branches/#{other_branch.id}/preparation-tickets/" \
      "#{second_ticket.id}/items/#{second_ticket.preparation_item_records.first.id}/starts"
    post wrong_scope_path,
      params: {},
      headers: mutation_headers(
        cookie,
        idempotency_key: "preparation-wrong-scope-key",
        etag: %Q("v0")
      ),
      as: :json
    expect(response).to have_http_status(:not_found)
    expect(response.parsed_body.dig("error", "code")).to eq("resource_not_found")
  end

  it "rolls business state and receipts back when canonical Audit append fails" do
    cookie = sign_in_owner
    grant_workforce_capability("pos.preparation.work.execute")
    item = first_ticket.preparation_item_records.first
    install_preparation_audit_failure!

    post "/api/v1/branches/#{branch.id}/preparation-tickets/#{first_ticket.id}/items/#{item.id}/starts",
      params: {},
      headers: mutation_headers(
        cookie,
        idempotency_key: "preparation-audit-rollback-key",
        etag: %Q("v0")
      ),
      as: :json

    expect(response).to have_http_status(:service_unavailable)
    expect(response.parsed_body.dig("error", "code")).to eq("service_unavailable")
    expect(first_ticket.reload).to have_attributes(status: "queued", lock_version: 0)
    expect(item.reload.status).to eq("queued")
    expect(Preparation::Infrastructure::Persistence::PreparationExecutionReceiptRecord
      .where(preparation_ticket_id: first_ticket.id)).to be_empty
  ensure
    remove_preparation_audit_failure!
  end

  it "shows partial work, records explicit readiness, and completes one whole-ticket handoff idempotently" do
    complete_ticket!(first_ticket)
    cookie = sign_in_owner
    grant_workforce_capability("pos.preparation.handoff.read")

    get "/api/v1/branches/#{branch.id}/preparation-handoffs", headers: { "Cookie" => cookie }
    expect(response).to have_http_status(:ok), response.body
    resources = response.parsed_body.fetch("data")
    partial = resources.find { |resource| resource.dig("attributes", "ticket_id") == second_ticket.id }
    completed = resources.find { |resource| resource.dig("attributes", "ticket_id") == first_ticket.id }
    expect(partial.dig("attributes", "status")).to eq("preparing")
    expect(partial.dig("attributes", "completed_item_count")).to eq(0)
    expect(completed.dig("attributes", "status")).to eq("awaiting_ready")
    expect(completed.dig("attributes", "items", 0)).to include(
      "product_name" => "Cold Brew", "quantity" => 2, "status" => "completed"
    )

    grant_workforce_capability("pos.preparation.handoff.execute")
    headers = mutation_headers(
      cookie,
      idempotency_key: "stage-c-handoff-ready-0001",
      etag: %Q("v0")
    )
    post "/api/v1/branches/#{branch.id}/preparation-tickets/#{first_ticket.id}/readiness-confirmations",
      params: {}, headers: headers, as: :json
    expect(response).to have_http_status(:created), response.body
    expect(response.headers.fetch("Idempotent-Replayed")).to eq("false")
    handoff_id = response.parsed_body.dig("data", "id")

    post "/api/v1/branches/#{branch.id}/preparation-tickets/#{first_ticket.id}/readiness-confirmations",
      params: {}, headers: headers, as: :json
    expect(response).to have_http_status(:ok), response.body
    expect(response.headers.fetch("Idempotent-Replayed")).to eq("true")

    post "/api/v1/branches/#{branch.id}/preparation-handoffs/#{handoff_id}/completions",
      params: { data: { linkage_basis: "order_reference", confirmation_method: "verbal_order_match" } },
      headers: mutation_headers(
        cookie,
        idempotency_key: "stage-c-handoff-complete-0001",
        etag: %Q("v0")
      ),
      as: :json
    expect(response).to have_http_status(:ok), response.body
    expect(response.parsed_body.dig("data", "attributes", "status")).to eq("handed_over")

    completion_headers = mutation_headers(
      cookie,
      idempotency_key: "stage-c-handoff-complete-0001",
      etag: %Q("v0")
    )
    post "/api/v1/branches/#{branch.id}/preparation-handoffs/#{handoff_id}/completions",
      params: { data: { linkage_basis: "order_reference", confirmation_method: "verbal_order_match" } },
      headers: completion_headers,
      as: :json
    expect(response).to have_http_status(:ok), response.body
    expect(response.headers.fetch("Idempotent-Replayed")).to eq("true")

    post "/api/v1/branches/#{branch.id}/preparation-handoffs/#{handoff_id}/completions",
      params: { data: { linkage_basis: "order_reference", confirmation_method: "table_presence" } },
      headers: completion_headers,
      as: :json
    expect(response).to have_http_status(:unprocessable_content)
    expect(Preparation::Infrastructure::Persistence::PreparationHandoffEventRecord
      .where(preparation_handoff_id: handoff_id).pluck(:event_type))
      .to contain_exactly("ready_confirmed", "handed_over")

    post "/api/v1/branches/#{branch.id}/preparation-tickets/#{second_ticket.id}/readiness-confirmations",
      params: {},
      headers: mutation_headers(
        cookie,
        idempotency_key: "stage-c-handoff-unprepared-0001",
        etag: %Q("v0")
      ),
      as: :json
    expect(response).to have_http_status(:not_found)

    other_branch = create(:branch_record, brand: brand)
    post "/api/v1/branches/#{other_branch.id}/preparation-handoffs/#{handoff_id}/completions",
      params: { data: { linkage_basis: "order_reference", confirmation_method: "verbal_order_match" } },
      headers: mutation_headers(
        cookie,
        idempotency_key: "stage-c-handoff-wrong-branch-0001",
        etag: %Q("v1")
      ),
      as: :json
    expect(response).to have_http_status(:not_found)
  end

  it "tracks browser printing, unknown outcomes, and exact-snapshot reprints without redispatch" do
    complete_ticket!(first_ticket)
    dispatch_count = Preparation::Infrastructure::Persistence::DispatchRecord.count
    cookie = sign_in_owner
    grant_workforce_capability("pos.print_jobs.execute")

    post "/api/v1/branches/#{branch.id}/print-jobs",
      params: { data: { source_kind: "preparation_ticket", source_id: first_ticket.id } },
      headers: mutation_headers(
        cookie,
        idempotency_key: "stage-c-print-create-0001",
        etag: %Q("v0")
      ),
      as: :json
    expect(response).to have_http_status(:created), response.body
    job_id = response.parsed_body.dig("data", "id")
    original_document = response.parsed_body.dig("data", "attributes", "document")
    original_fingerprint = response.parsed_body.dig("data", "attributes", "document_fingerprint")

    post "/api/v1/branches/#{branch.id}/print-jobs/#{job_id}/submissions",
      params: {},
      headers: mutation_headers(
        cookie,
        idempotency_key: "stage-c-print-submit-0001",
        etag: %Q("v0")
      ),
      as: :json
    expect(response).to have_http_status(:ok), response.body
    expect(response.parsed_body.dig("data", "attributes", "status")).to eq("submitted_to_browser")

    post "/api/v1/branches/#{branch.id}/print-jobs/#{job_id}/unknown-outcomes",
      params: { data: { reason: "Hộp thoại đóng nhưng chưa xác minh được giấy in" } },
      headers: mutation_headers(
        cookie,
        idempotency_key: "stage-c-print-unknown-0001",
        etag: %Q("v1")
      ),
      as: :json
    expect(response).to have_http_status(:ok), response.body
    expect(response.parsed_body.dig("data", "attributes", "status")).to eq("unknown")

    post "/api/v1/branches/#{branch.id}/print-jobs",
      params: {
        data: {
          source_kind: "preparation_ticket",
          source_id: first_ticket.id,
          original_print_job_id: job_id,
          reprint_reason: "Bản đầu chưa xác định kết quả"
        }
      },
      headers: mutation_headers(
        cookie,
        idempotency_key: "stage-c-print-reprint-0001",
        etag: %Q("v0")
      ),
      as: :json
    expect(response).to have_http_status(:created), response.body
    expect(response.parsed_body.dig("data", "attributes", "document")).to eq(original_document)
    expect(response.parsed_body.dig("data", "attributes", "document_fingerprint"))
      .to eq(original_fingerprint)

    post "/api/v1/branches/#{branch.id}/print-jobs",
      params: {
        data: {
          source_kind: "preparation_ticket",
          source_id: first_ticket.id,
          original_print_job_id: job_id,
          reprint_reason: "Lý do khác"
        }
      },
      headers: mutation_headers(
        cookie,
        idempotency_key: "stage-c-print-reprint-0001",
        etag: %Q("v0")
      ),
      as: :json
    expect(response).to have_http_status(:unprocessable_content)
    expect(Preparation::Infrastructure::Persistence::DispatchRecord.count).to eq(dispatch_count)
  end

  it "hides previous-day Print Jobs and rejects known previous-day source IDs without history authority" do
    old_ticket = create_preparation_ticket(
      id: "44444444-4444-4444-8444-444444444444",
      order_number: "AF-PREP-PREVIOUS-DAY",
      created_at: now - 2.days
    )
    old_job = FrontlineOperationsComposition.print_job_repository.create(
      id: SecureRandom.uuid,
      brand_id: brand.id,
      branch_id: branch.id,
      original_print_job_id: nil,
      source_kind: "preparation_ticket",
      source_id: old_ticket.id,
      source_number: old_ticket.order_number_snapshot,
      intended_destination: "preparation_bar",
      document_snapshot: { "document_type" => "preparation_ticket", "private" => "old snapshot" },
      document_fingerprint: "d" * 64,
      reprint_reason: nil,
      actor_id: owner.id,
      idempotency_key: "previous-day-print-fixture",
      occurred_at: now - 2.days
    )
    cookie = sign_in_owner
    grant_workforce_capability("pos.print_jobs.read")
    grant_workforce_capability("pos.print_jobs.execute")

    get "/api/v1/branches/#{branch.id}/print-jobs", headers: { "Cookie" => cookie }
    expect(response).to have_http_status(:ok), response.body
    expect(response.parsed_body.fetch("data").pluck("id")).not_to include(old_job.id)
    expect(response.body).not_to include("old snapshot")

    post "/api/v1/branches/#{branch.id}/print-jobs",
      params: { data: { source_kind: "preparation_ticket", source_id: old_ticket.id } },
      headers: mutation_headers(
        cookie,
        idempotency_key: "previous-day-print-rejected",
        etag: %Q("v0")
      ),
      as: :json
    expect(response).to have_http_status(:not_found), response.body

    grant_workforce_capability("pos.orders.history.read")
    get "/api/v1/branches/#{branch.id}/print-jobs", headers: { "Cookie" => cookie }
    expect(response).to have_http_status(:ok), response.body
    expect(response.parsed_body.fetch("data").pluck("id")).to include(old_job.id)

    post "/api/v1/branches/#{branch.id}/print-jobs",
      params: { data: { source_kind: "preparation_ticket", source_id: old_ticket.id } },
      headers: mutation_headers(
        cookie,
        idempotency_key: "previous-day-print-allowed",
        etag: %Q("v0")
      ),
      as: :json
    expect(response).to have_http_status(:created), response.body
  end

  private

  def complete_ticket!(record)
    repository = Preparation::Infrastructure::Persistence::ActiveRecordPreparationTicketRepository.new
    ticket = repository.lock(record.id)
    item_id = ticket.items.first.id
    ticket.start_item(item_id: item_id, actor_id: owner.id, expected_version: 0, now: now - 3.seconds)
    ticket.complete_item(item_id: item_id, actor_id: owner.id, expected_version: 1, now: now - 2.seconds)
    ticket.complete(actor_id: owner.id, expected_version: 2, now: now - 1.second)
    repository.save(ticket)
    record.reload
  end

  def sign_in_owner
    post "/api/v1/auth/session",
      params: {
        brand_id: brand.id,
        username: owner.username,
        password: password
      },
      headers: { "Origin" => "http://localhost:5173" }
    expect(response).to have_http_status(:created)
    cookie = response.headers.fetch("Set-Cookie").split(";", 2).first
    @csrf_token = response.parsed_body.dig("session", "csrf_token")
    select_permission_profile_branch(
      membership: workforce_membership,
      csrf_token: @csrf_token,
      cookie:
    )
    cookie
  end

  def mutation_headers(cookie, idempotency_key:, etag:)
    {
      "Cookie" => cookie,
      "Origin" => "http://localhost:5173",
      "X-CSRF-Token" => @csrf_token,
      "Idempotency-Key" => idempotency_key,
      "If-Match" => etag
    }
  end

  def install_preparation_audit_failure!
    ActiveRecord::Base.connection.execute <<~SQL
      CREATE FUNCTION fail_preparation_human_audit() RETURNS trigger AS $$
      BEGIN
        IF NEW.producer_key = 'preparation.pos_operations' THEN
          RAISE EXCEPTION 'injected preparation human audit failure';
        END IF;
        RETURN NEW;
      END;
      $$ LANGUAGE plpgsql;
      CREATE TRIGGER fail_preparation_human_audit
      BEFORE INSERT ON public.brand_audit_events
      FOR EACH ROW EXECUTE FUNCTION fail_preparation_human_audit();
    SQL
  end

  def remove_preparation_audit_failure!
    ActiveRecord::Base.connection.execute(
      "DROP TRIGGER IF EXISTS fail_preparation_human_audit ON public.brand_audit_events"
    )
    ActiveRecord::Base.connection.execute("DROP FUNCTION IF EXISTS fail_preparation_human_audit()")
  end

  def grant_workforce_capability(action_code)
    grant_permission_profile_capability(membership: workforce_membership, capability: action_code)
  end

  def create_preparation_ticket(id:, order_number:, created_at:)
    order = create_order_draft_record(
      actor_id: owner.id,
      branch_id: branch.id,
      channel: "takeaway",
      total_amount: 80_000,
      currency_code: "VND",
      idempotency_key: "#{order_number}-draft",
      now: created_at - 3.seconds
    )
    order.update!(order_number: order_number)
    order = confirm_order_record(
      order_id: order.id,
      actor_id: owner.id,
      idempotency_key: "#{order_number}-confirm",
      expected_version: order.lock_version,
      now: created_at - 2.seconds
    )
    source_item = create_source_item(order: order, confirmed_at: created_at - 2.seconds)
    dispatch = Preparation::Infrastructure::Persistence::DispatchRecord.create!(
      order_id: order.id,
      payment_id: payment_for(order).id,
      branch_id: branch.id,
      status: "pending",
      idempotency_key: "#{order_number}-dispatch",
      requested_at: created_at - 1.second,
      created_at: created_at - 1.second,
      updated_at: created_at - 1.second
    )
    ticket = Preparation::Domain::Aggregates::PreparationTicket.queued(
      id: id,
      dispatch_id: dispatch.id,
      order_id: order.id,
      brand_id: brand.id,
      branch_id: branch.id,
      order_number: order_number,
      order_created_at: order.created_at,
      source_snapshot_fingerprint: "c" * 64,
      items: [
        {
          id: SecureRandom.uuid,
          source_order_item_id: source_item.id,
          product_id: source_item.product_id,
          product_name: source_item.product_name_snapshot,
          variant_id: source_item.variant_id,
          variant_name: source_item.variant_name_snapshot,
          modifier_snapshot: source_item.modifier_snapshot,
          source_confirmed_at: source_item.confirmed_at,
          source_price_version_id: source_item.price_version_id,
          source_publication_decision_reference: source_item.publication_decision_reference,
          source_quote_evidence_fingerprint: source_item.quote_evidence_fingerprint,
          quantity: source_item.quantity,
          note: source_item.note,
          created_at: created_at
        }
      ],
      accepted_at: created_at
    )
    Preparation::Infrastructure::Persistence::ActiveRecordPreparationTicketRepository.new.add(ticket)
    Preparation::Infrastructure::Persistence::PreparationTicketRecord.find(ticket.id)
  end

  def create_source_item(order:, confirmed_at:)
    Orders::Infrastructure::Persistence::OrderItemRecord.create!(
      order_id: order.id,
      category_id: SecureRandom.uuid,
      category_name_snapshot: "Coffee",
      product_id: SecureRandom.uuid,
      product_name_snapshot: "Cold Brew",
      variant_id: SecureRandom.uuid,
      variant_name_snapshot: "Regular",
      modifier_snapshot: [ { "name" => "No ice" } ],
      price_version_id: SecureRandom.uuid,
      publication_decision_reference: SecureRandom.uuid,
      unit_price_amount: 40_000,
      quantity: 2,
      line_total_amount: 80_000,
      currency_code: "VND",
      menu_revision: 1,
      quote_evaluated_at: confirmed_at - 1.second,
      quote_accepted_at: confirmed_at - 1.second,
      quote_evidence_fingerprint: "b" * 64,
      note: "Mang đi",
      confirmed_at: confirmed_at,
      created_at: confirmed_at,
      updated_at: confirmed_at
    )
  end

  def application_query_returning(result)
    Class.new do
      define_method(:initialize) { |value| @result = value }
      define_method(:call) { |**| @result }
    end.new(result)
  end
end
