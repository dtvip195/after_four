require "rails_helper"

RSpec.describe "Catalog commercial read API", type: :request do
  let(:organization) { create(:organization_record) }
  let(:brand) { create(:brand_record, organization:) }
  let(:branch) { create(:branch_record, brand:) }
  let(:approver) { create(:identity_user_record, organization_id: organization.id) }
  let(:password) { "correct horse battery staple" }
  let(:owner) do
    create(
      :identity_user_record,
      organization_id: organization.id,
      username: "commercial-read-owner",
      password:,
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
  let(:category) do
    create(:category_record, brand_record: brand, name: "Coffee").tap do |record|
      record.update!(lifecycle_status: "active")
    end
  end
  let(:product) do
    create(:product_record, category:, name: "Salt Coffee").tap do |record|
      record.update!(lifecycle_status: "active")
    end
  end
  let(:variant) do
    create(:product_variant_record, product:, name: "Regular", customer_visible: true).tap do |record|
      record.update!(lifecycle_status: "active")
    end
  end

  it "serves the real bounded Branch menu with authoritative published price evidence" do
    create_complete_commercial_terms
    cookie, = sign_in_owner
    grant_owner_mfa

    get "/api/v1/branches/#{branch.id}/menu",
      params: { page: { limit: 1 } },
      headers: { "Cookie" => cookie }

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.dig("data", "type")).to eq("branch_commercial_menu")
    item = response.parsed_body.dig("data", "attributes", "items", 0)
    expect(item).to include(
      "branch_id" => branch.id,
      "variant_id" => variant.id,
      "sellable" => true,
      "rejection_reasons" => []
    )
    expect(item.fetch("price")).to include(
      "amount_minor" => "33000",
      "currency_code" => "VND"
    )
    expect(item.dig("price", "price_version_id")).to be_present
    expect(response.parsed_body.dig("meta", "page")).to include(
      "limit" => 1,
      "has_more" => false,
      "next_cursor" => nil
    )
  end

  it "reports unpublished menu and missing price without a fallback" do
    create(
      :catalog_branch_assortment_record,
      branch_record: branch,
      variant_record: variant,
      included: true,
      available: true
    )
    cookie, = sign_in_owner
    grant_owner_mfa

    get "/api/v1/branches/#{branch.id}/menu", headers: { "Cookie" => cookie }

    expect(response).to have_http_status(:ok)
    item = response.parsed_body.dig("data", "attributes", "items", 0)
    expect(item.fetch("sellable")).to be(false)
    expect(item.fetch("price")).to be_nil
    expect(item.fetch("rejection_reasons")).to contain_exactly(
      "menu_not_published",
      "no_effective_published_price"
    )
  end

  it "validates supplied modifiers without accepting a client price" do
    group, option = create_complete_commercial_terms(with_modifier: true)
    cookie, csrf = sign_in_owner
    grant_owner_mfa

    post "/api/v1/branches/#{branch.id}/catalog-quotes",
      params: {
        data: {
          variant_id: variant.id,
          selections: { group.id => [ option.id ] }
        }
      },
      headers: quote_headers(cookie, csrf)

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.dig("data", "attributes")).to include(
      "sellable" => true,
      "accepted" => true,
      "selections_valid" => true
    )

    post "/api/v1/branches/#{branch.id}/catalog-quotes",
      params: { data: { variant_id: variant.id, selections: {}, amount_minor: 1 } },
      headers: quote_headers(cookie, csrf)

    expect(response).to have_http_status(:unprocessable_content)
    expect(response.parsed_body.dig("error", "code")).to eq("invalid_quote")
  end

  it "requires exact MFA and conceals another Organization Branch" do
    cookie, = sign_in_owner

    get "/api/v1/branches/#{branch.id}/menu", headers: { "Cookie" => cookie }
    expect(response).to have_http_status(:forbidden)

    other_organization = create(:organization_record)
    other_brand = create(:brand_record, organization: other_organization)
    other_branch = create(:branch_record, brand: other_brand)
    grant_owner_mfa
    get "/api/v1/branches/#{other_branch.id}/menu", headers: { "Cookie" => cookie }

    expect(response).to have_http_status(:not_found)
    expect(response.parsed_body.dig("error", "code")).to eq("resource_not_found")
  end

  private

  def sign_in_owner
    post "/api/v1/auth/session",
      params: { organization_id: organization.id, username: owner.username, password: },
      headers: { "Origin" => "http://localhost:5173" }
    expect(response).to have_http_status(:created)
    [
      response.headers.fetch("Set-Cookie").split(";", 2).first,
      response.parsed_body.dig("session", "csrf_token")
    ]
  end

  def grant_owner_mfa
    session = Identity::Infrastructure::Persistence::AuthenticationSessionRecord.find_by!(user_id: owner.id)
    Identity::Infrastructure::Persistence::SessionMfaAssuranceRecord.create!(
      session_id: session.id,
      user_id: owner.id,
      organization_id: organization.id,
      branch_id: nil,
      action_code: "pos.catalog.menu.read",
      factor_class: "test",
      verified_at: now - 1.minute,
      expires_at: now + 5.minutes
    )
  end

  def quote_headers(cookie, csrf)
    {
      "Cookie" => cookie,
      "Origin" => "http://localhost:5173",
      "X-CSRF-Token" => csrf
    }
  end

  def create_complete_commercial_terms(with_modifier: false)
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
    return unless with_modifier

    group = Catalog::Infrastructure::Persistence::ModifierGroupRecord.create!(
      brand_id: brand.id,
      code: "SUGAR",
      name: "Sugar",
      minimum_selections: 1,
      maximum_selections: 1,
      lifecycle_status: "active"
    )
    option = Catalog::Infrastructure::Persistence::ModifierOptionRecord.create!(
      brand_id: brand.id,
      modifier_group_id: group.id,
      code: "NORMAL",
      name: "Normal",
      lifecycle_status: "active"
    )
    Catalog::Infrastructure::Persistence::ModifierApplicationRecord.create!(
      brand_id: brand.id,
      modifier_group_id: group.id,
      product_id: product.id,
      variant_id: variant.id,
      enabled: true
    )
    [ group, option ]
  end
end
