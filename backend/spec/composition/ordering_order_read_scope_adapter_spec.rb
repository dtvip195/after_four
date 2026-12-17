require "rails_helper"

RSpec.describe OrderingOrderReadScopeAdapter do
  let(:brand_id) { "11111111-1111-4111-8111-111111111111" }
  let(:branch_id) { "22222222-2222-4222-8222-222222222222" }
  let(:at) { Time.utc(2026, 3, 8, 12, 0, 0) }
  let(:directory_query) { instance_double(BrandManagement::Application::Queries::ReadOperationalContextDirectory) }

  it "issues a sealed current-business-day scope for Staff using the exact Branch timezone" do
    allow(directory_query).to receive(:call).and_return(directory_result(timezone_name: "America/New_York"))

    scope = described_class.new(directory_query:).call(
      identity_authorization: authorization(role_key: "staff")
    )

    expect(Orders::Application::Contracts::OrderReadScope).to be_trusted(scope)
    expect(scope).to have_attributes(
      mode: :current_business_day,
      branch_id: branch_id,
      starts_at: Time.utc(2026, 3, 8, 5, 0, 0),
      ends_at: Time.utc(2026, 3, 9, 4, 0, 0)
    )
  end

  it "fails a compatibility profile without a canonical role down to Staff visibility" do
    allow(directory_query).to receive(:call).and_return(directory_result(timezone_name: "Asia/Tokyo"))

    scope = described_class.new(directory_query:).call(
      identity_authorization: authorization(role_key: nil)
    )

    expect(scope.mode).to eq(:current_business_day)
    expect(scope.starts_at).to eq(Time.utc(2026, 3, 7, 15, 0, 0))
    expect(scope.ends_at).to eq(Time.utc(2026, 3, 8, 15, 0, 0))
  end

  it "issues unrestricted scopes for the exact history capability and current Brand ownership" do
    allow(directory_query).to receive(:call)
    adapter = described_class.new(directory_query:)

    manager_scope = adapter.call(identity_authorization: authorization(
      role_key: nil,
      granted_capabilities: %w[pos.orders.read pos.orders.history.read]
    ))
    owner_scope = adapter.call(
      identity_authorization: authorization(role_key: "owner", authority_kind: :brand_ownership)
    )

    expect(manager_scope).to have_attributes(mode: :all, branch_id:, starts_at: nil, ends_at: nil)
    expect(owner_scope).to have_attributes(mode: :all, branch_id:, starts_at: nil, ends_at: nil)
    expect(directory_query).not_to have_received(:call)
  end

  it "does not grant history from the Manager label without the exact capability" do
    allow(directory_query).to receive(:call).and_return(directory_result(timezone_name: "Asia/Tokyo"))

    scope = described_class.new(directory_query:).call(
      identity_authorization: authorization(role_key: "manager")
    )

    expect(scope.mode).to eq(:current_business_day)
  end

  it "fails closed for a missing exact Branch, invalid timezone, or forged authorization" do
    missing_result = directory_result(timezone_name: "Asia/Tokyo", directory_branch_id: SecureRandom.uuid)
    allow(directory_query).to receive(:call).and_return(missing_result)
    adapter = described_class.new(directory_query:)

    expect do
      adapter.call(identity_authorization: authorization(role_key: "staff"))
    end.to raise_error(Orders::Domain::Errors::RuleViolation, /Branch context/)

    allow(directory_query).to receive(:call).and_return(directory_result(timezone_name: "Not/A_Zone"))
    expect do
      adapter.call(identity_authorization: authorization(role_key: "staff"))
    end.to raise_error(Orders::Domain::Errors::RuleViolation, /Branch context/)

    expect do
      adapter.call(identity_authorization: Object.new)
    end.to raise_error(Orders::Domain::Errors::RuleViolation, /authorization/)
  end

  def authorization(role_key:, authority_kind: :permission_profile,
    granted_capabilities: [ "pos.orders.read" ])
    Identity::Application::Contracts::BusinessAuthorization.__send__(
      :issue,
      user_id: "33333333-3333-4333-8333-333333333333",
      session_id: "44444444-4444-4444-8444-444444444444",
      brand_id:,
      branch_id:,
      capability: Identity::Domain::ValueObjects::PosCapability::ORDERS_READ,
      authority_kind:,
      membership_id: "55555555-5555-4555-8555-555555555555",
      granted_capabilities:,
      employee_id: authority_kind == :permission_profile ? "66666666-6666-4666-8666-666666666666" : nil,
      evaluated_at: at,
      assurance_reference: nil,
      correlation_reference: "77777777-7777-4777-8777-777777777777",
      role_key:
    )
  end

  def directory_result(timezone_name:, directory_branch_id: branch_id)
    contracts = BrandManagement::Application::Contracts
    branch = contracts::OperationalContextBranch.new(
      id: directory_branch_id,
      name: "Branch",
      timezone_name:
    )
    brand = contracts::OperationalContextBrand.new(id: brand_id, name: "Brand", branches: [ branch ])
    directory = contracts::OperationalContextDirectory.new(id: brand_id, name: "Brand", brands: [ brand ])
    contracts::ReadOperationalContextDirectoryResult.found(directory)
  end
end
