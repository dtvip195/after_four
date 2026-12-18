require "rails_helper"

RSpec.describe "Owner operational authorization adapters" do
  Capability = Identity::Domain::ValueObjects::PosCapability

  cases = [
    [ "Payment settlement", -> { PaymentCommandAuthorizationAdapter.new },
      Capability::PAYMENTS_CASH_CONFIRM, {} ],
    [ "Payment financial", -> { PaymentFinancialAuthorizationAdapter.new(
      capability: Capability::PAYMENTS_REFUND_REQUEST
    ) }, Capability::PAYMENTS_REFUND_REQUEST, {} ],
    [ "Preparation execution", -> { PreparationCommandAuthorizationAdapter.new },
      Capability::PREPARATION_WORK_EXECUTE, {
        operation: :item_start,
        visibility_scope: Preparation::Application::Contracts::OrderVisibilityScope.new(
          mode: :all, branch_id: "40000000-0000-4000-8000-000000000001"
        )
      } ],
    [ "Preparation remake", -> { RemakeAuthorizationAdapter.new },
      Capability::PREPARATION_REMAKES_REQUEST, { operation: :request } ],
    [ "Cash", -> { CashOperationAuthorizationAdapter.new },
      Capability::CASH_SESSIONS_OPEN, { operation: :open } ],
    [ "Daily Closing", -> { DailyClosingAuthorizationAdapter.new },
      Capability::REPORTING_DAILY_CLOSE_READ, { operation: :read } ],
    [ "Inventory", -> { InventoryAuthorizationAdapter.new },
      Capability::INVENTORY_READ, { operation: :read } ],
    [ "Customer", -> { CustomerAuthorizationAdapter.new },
      Capability::CUSTOMERS_READ, { operation: :read } ],
    [ "Loyalty", -> { LoyaltyAuthorizationAdapter.new },
      Capability::LOYALTY_READ, { operation: :read } ]
  ]

  cases.each do |name, adapter_factory, capability, extra|
    it "issues #{name} authority from current Brand ownership" do
      authorization = adapter_factory.call.call(
        identity_authorization: owner_authorization(capability:),
        **extra
      )

      expect(authorization.authority_kind).to eq(:brand_ownership)
      expect(authorization.actor_id).to eq("10000000-0000-4000-8000-000000000001")
    end
  end

  def owner_authorization(capability:)
    Identity::Application::Contracts::BusinessAuthorization.__send__(
      :issue,
      user_id: "10000000-0000-4000-8000-000000000001",
      session_id: "20000000-0000-4000-8000-000000000001",
      brand_id: "30000000-0000-4000-8000-000000000001",
      branch_id: "40000000-0000-4000-8000-000000000001",
      capability:,
      authority_kind: :brand_ownership,
      membership_id: "10000000-0000-4000-8000-000000000001",
      granted_capabilities: AccessControl::Domain::PermissionCatalogue.identifiers,
      employee_id: nil,
      evaluated_at: Time.current,
      assurance_reference: Identity::Application::Contracts::SafeFailureReference.new(
        "10000000-0000-4000-8000-000000000001"
      ),
      correlation_reference: Identity::Application::Contracts::SafeFailureReference.new(
        "50000000-0000-4000-8000-000000000001"
      ),
      role_key: "owner"
    )
  end
end
