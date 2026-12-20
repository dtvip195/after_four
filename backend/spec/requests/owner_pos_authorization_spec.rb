require "rails_helper"

RSpec.describe "Owner POS authorization", type: :request do
  let(:password) { "owner correct horse battery staple" }
  let(:brand) { create(:brand_record, slug: "owner-pos-brand") }
  let(:branch) { create(:branch_record, brand:, name: "Hà Nội", platform_status: "active") }
  let(:other_branch) { create(:branch_record, brand:, name: "Đà Nẵng", platform_status: "active") }
  let(:foreign_branch) { create(:branch_record, brand: create(:brand_record), platform_status: "active") }
  let(:owner) do
    Identity::Infrastructure::Persistence::OwnerIdentityRecord.create!(
      owner_code: "owner.pos",
      display_name: "Owner POS",
      password:,
      password_confirmation: password,
      password_changed_at: Time.current,
      status: "active",
      activated_at: Time.current
    )
  end
  let!(:assignment) do
    Identity::Infrastructure::Persistence::OwnerBrandAssignmentRecord.create!(
      owner_identity: owner,
      brand_id: brand.id,
      status: "active",
      assigned_at: Time.current,
      assigned_by_type: "system_migration",
      assigned_by_id: SecureRandom.uuid
    )
  end
  let!(:old_order) { create_order(branch, "AF-OWNER-HISTORY", 2.days.ago) }
  let!(:other_order) { create_order(other_branch, "AF-OWNER-OTHER", 3.days.ago) }
  let!(:foreign_order) { create_order(foreign_branch, "AF-OWNER-FOREIGN", Time.current) }

  before do
    post "/api/v1/owner/authentication/verification",
      params: { brand_id: brand.slug, owner_id: owner.owner_code, password: },
      headers: { "Origin" => "http://localhost:5173", "REMOTE_ADDR" => "198.51.100.44" },
      as: :json
    expect(response).to have_http_status(:created), response.body
    @csrf = response.parsed_body.dig("session", "csrf_token")
  end

  it "discovers an authenticated Owner session without exposing identity" do
    get "/api/v1/auth/session-availability"
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body).to eq("kind" => "owner")
    expect(response.headers["Cache-Control"]).to include("no-store")
    get "/api/v1/owner/session"
    expect(response).to have_http_status(:ok)
  end

  it "requires the server-selected Branch and gives ownership unrestricted history in that Branch" do
    get "/api/v1/owner/session/branches", as: :json
    expect(response).to have_http_status(:ok), response.body
    expect(response.parsed_body.dig("data", "attributes", "branches").pluck("id"))
      .to contain_exactly(branch.id, other_branch.id)
    expect(response.parsed_body.dig("data", "attributes", "role_key")).to eq("owner")
    expect(response.parsed_body.dig("data", "attributes", "capability_codes"))
      .to contain_exactly(*AccessControl::Domain::PermissionCatalogue.identifiers)

    get "/api/v1/branches/#{branch.id}/orders/#{old_order.id}", as: :json
    expect(response).to have_http_status(:not_found)

    select_branch(branch)

    get "/api/v1/branches/#{branch.id}/orders/#{old_order.id}", as: :json
    expect(response).to have_http_status(:ok), response.body
    expect(response.parsed_body.dig("data", "id")).to eq(old_order.id)

    get "/api/v1/branches/#{other_branch.id}/orders/#{other_order.id}", as: :json
    expect(response).to have_http_status(:not_found)

    select_branch(other_branch)
    get "/api/v1/branches/#{other_branch.id}/orders/#{other_order.id}", as: :json
    expect(response).to have_http_status(:ok), response.body
  end

  it "cannot select or access another Brand and loses authority with ownership" do
    patch "/api/v1/owner/session/branch",
      params: { branch_id: foreign_branch.id },
      headers: owner_headers,
      as: :json
    expect(response).to have_http_status(:not_found)

    select_branch(branch)
    get "/api/v1/branches/#{foreign_branch.id}/orders/#{foreign_order.id}", as: :json
    expect(response).to have_http_status(:not_found)

    end_assignment_for_fixture!
    get "/api/v1/branches/#{branch.id}/orders/#{old_order.id}", as: :json
    expect(response).to have_http_status(:unauthorized)
  end

  it "can create a POS draft in the selected Branch without a fake workforce role" do
    select_branch(branch)

    post "/api/v1/branches/#{branch.id}/orders",
      params: { data: { channel: "takeaway", currency_code: "VND" } },
      headers: owner_headers.merge("Idempotency-Key" => "owner-pos-draft-0001"),
      as: :json

    expect(response).to have_http_status(:created), response.body
    created = Orders::Infrastructure::Persistence::OrderRecord.find(
      response.parsed_body.dig("data", "id")
    )
    expect(created).to have_attributes(
      branch_id: branch.id,
      created_by_actor_id: assignment.id,
      status: "draft"
    )
  end

  it "can cancel an eligible order with retained ownership provenance" do
    select_branch(branch)

    post "/api/v1/branches/#{branch.id}/orders/#{old_order.id}/cancellations",
      params: { data: { reason: "  Khách đổi quyết định  " } },
      headers: owner_headers.merge("Idempotency-Key" => "owner-order-cancel-0001"),
      as: :json

    expect(response).to have_http_status(:created), response.body
    expect(old_order.reload.status).to eq("cancelled")
    cancellation = Orders::Infrastructure::Persistence::OrderCancellationCaseRecord.find_by!(
      order_id: old_order.id
    )
    expect(cancellation).to have_attributes(
      branch_id: branch.id,
      order_status_snapshot: "confirmed",
      reason: "Khách đổi quyết định",
      requested_by_actor_id: assignment.id,
      executed_by_actor_id: assignment.id
    )
    expect(cancellation.requested_at).to be_present
    expect(cancellation.executed_at).to be_present
  end

  it "can read Brand Catalog data through the selected Branch context" do
    select_branch(branch)

    get "/api/v1/brands/#{brand.id}/catalog-administration?branch_id=#{branch.id}"

    expect(response).to have_http_status(:ok), response.body
    expect(response.parsed_body.dig("data", "attributes")).to include(
      "brand_id" => brand.id,
      "branch_id" => branch.id
    )

    get "/api/v1/catalog-contexts"
    expect(response).to have_http_status(:ok), response.body
    expect(
      response.parsed_body.dig("data", "attributes", "brands").sole.fetch("branches").pluck("id")
    ).to contain_exactly(branch.id, other_branch.id)
  end

  private

  def select_branch(target)
    get "/api/v1/owner/session/branches", as: :json
    version = response.parsed_body.dig("data", "attributes", "version")
    patch "/api/v1/owner/session/branch",
      params: { branch_id: target.id },
      headers: owner_headers.merge("If-Match" => %Q("v#{version}")),
      as: :json
    expect(response).to have_http_status(:ok), response.body
  end

  def owner_headers
    {
      "Origin" => "http://localhost:5173",
      "X-Owner-CSRF-Token" => @csrf
    }
  end

  def end_assignment_for_fixture!
    connection = ActiveRecord::Base.connection
    connection.execute(<<~SQL)
      ALTER TABLE owner_brand_assignments
        DISABLE TRIGGER owner_brand_assignments_protect_governance
    SQL
    assignment.update!(
      status: "ended",
      ended_at: Time.current,
      end_reason: "owner_pos_request_spec"
    )
  ensure
    connection&.execute(<<~SQL)
      ALTER TABLE owner_brand_assignments
        ENABLE TRIGGER owner_brand_assignments_protect_governance
    SQL
  end

  def create_order(target_branch, order_number, created_at)
    Orders::Infrastructure::Persistence::OrderRecord.create!(
      branch_id: target_branch.id,
      created_by_actor_id: owner.id,
      order_number:,
      channel: "takeaway",
      status: "confirmed",
      total_amount: 85_000,
      currency_code: "VND",
      creation_idempotency_key: SecureRandom.uuid,
      creation_request_fingerprint: Digest::SHA256.hexdigest(SecureRandom.uuid),
      created_at:,
      updated_at: created_at
    )
  end
end
