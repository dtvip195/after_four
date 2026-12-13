require "rails_helper"

RSpec.describe "Canonical WebAuthn Session MFA database authority" do
  AUTHORITY_FUNCTIONS = %w[
    order_open_commercial_transition
    payment_financial_authority_is_current
    payment_refund_authority_is_current
    payment_review_authority_is_current
    preparation_open_execution_transition
    reporting_daily_close_authority_is_current
  ].freeze

  it "accepts the canonical assurance without removing capability-specific compatibility" do
    rows = ApplicationRecord.connection.exec_query(<<~SQL).to_a
      SELECT procedures.proname AS name,
             pg_catalog.pg_get_functiondef(procedures.oid) AS definition
        FROM pg_catalog.pg_proc AS procedures
        JOIN pg_catalog.pg_namespace AS namespaces
          ON namespaces.oid = procedures.pronamespace
       WHERE namespaces.nspname = 'public'
         AND procedures.proname IN (#{AUTHORITY_FUNCTIONS.map { |name| quote(name) }.join(", ")})
       ORDER BY procedures.proname
    SQL

    expect(rows.pluck("name")).to eq(AUTHORITY_FUNCTIONS.sort)
    rows.each do |row|
      expect(row.fetch("definition")).to include(
        "assurances.action_code IN ('identity.session.mfa', p_capability)"
      ), row.fetch("name")
      expect(row.fetch("definition")).not_to include(
        "assurances.action_code = p_capability"
      ), row.fetch("name")
    end
  end

  def quote(value)
    ApplicationRecord.connection.quote(value)
  end
end
