require "spec_helper"
require_relative "../../../../app/contexts/identity/application/contracts/capability_identifier"
require_relative "../../../../app/contexts/identity/domain/value_objects/pos_capability"
require_relative "../../../../app/contexts/identity/domain/value_objects/role_code"
require_relative "../../../../app/contexts/identity/domain/policies/pos_capability_policy"

RSpec.describe Identity::Domain::ValueObjects::PosCapability do
  describe ".all" do
    it "contains exactly the approved POS capabilities" do
      expect(described_class.all.map(&:value)).to eq(
        [
          "pos.catalog.menu.read",
          "pos.catalog.availability.read",
          "pos.catalog.availability.manage",
          "pos.orders.read",
          "pos.orders.create",
          "pos.orders.update",
          "pos.orders.confirm",
          "pos.orders.hold",
          "pos.orders.exceptions.read",
          "pos.orders.cancel",
          "pos.orders.cancel.approve",
          "pos.orders.exceptions.close",
          "pos.payments.read",
          "pos.payments.cash.confirm",
          "pos.payments.evidence.submit",
          "pos.payments.bank.observe",
          "pos.payments.review.read",
          "pos.payments.reconciliation.approve",
          "pos.payments.refund.request",
          "pos.payments.refund.approve",
          "pos.payments.refund.execute",
          "pos.cash.sessions.read",
          "pos.cash.sessions.open",
          "pos.cash.sessions.count",
          "pos.cash.sessions.handover",
          "pos.cash.sessions.close",
          "pos.cash.sessions.force_close",
          "pos.cash.discrepancies.dispose",
          "pos.cash.movements.authorize",
          "pos.cash.movements.execute",
          "pos.preparation.dispatch.read",
          "pos.preparation.dispatch.recover",
          "pos.preparation.dispatch.retry",
          "pos.preparation.work.read",
          "pos.preparation.work.execute",
          "pos.preparation.handoff.read",
          "pos.preparation.handoff.execute",
          "pos.print_jobs.read",
          "pos.print_jobs.execute",
          "pos.preparation.remakes.read",
          "pos.preparation.remakes.request",
          "pos.preparation.remakes.approve",
          "pos.preparation.remakes.execute",
          "pos.reporting.daily_close.read",
          "pos.reporting.daily_close.prepare",
          "pos.reporting.daily_close.finalize",
          "pos.inventory.read",
          "pos.inventory.record",
          "pos.inventory.manage",
          "pos.inventory.approve",
          "pos.inventory.cost.read",
          "pos.customers.read",
          "pos.customers.register",
          "pos.customers.associate",
          "pos.customers.service",
          "pos.customers.manage",
          "pos.loyalty.read",
          "pos.loyalty.redeem",
          "pos.loyalty.adjust.request",
          "pos.loyalty.adjust.approve"
        ]
      )
    end
  end

  describe ".resolve" do
    it "resolves only exact approved values without parsing or wildcard behavior" do
      expect(described_class.resolve("pos.orders.read"))
        .to equal(described_class::ORDERS_READ)

      [
        "pos.orders",
        "pos.orders.*",
        "pos.orders.read.extra",
        "POS.ORDERS.READ",
        :"pos.orders.read",
        nil
      ].each do |candidate|
        expect(described_class.resolve(candidate)).to be_nil
      end
    end

    it "cannot be directly constructed or mutated" do
      expect { described_class.new("pos.orders.read") }.to raise_error(NoMethodError)
      expect { described_class.allocate }.to raise_error(NoMethodError)
      expect { described_class::ORDERS_READ.dup }.to raise_error(TypeError)
      expect { described_class::ORDERS_READ.clone }.to raise_error(TypeError)
      expect { Class.new(described_class) }.to raise_error(TypeError)
      expect(described_class::ORDERS_READ).to be_frozen
      expect(described_class::ORDERS_READ.value).to be_frozen
      expect(described_class.all).to be_frozen
    end
  end
end

RSpec.describe Identity::Domain::ValueObjects::RoleCode do
  it "contains only Owner, Branch Manager, and Staff" do
    expect(described_class.all.map(&:value)).to eq(%w[owner branch_manager staff])
    expect(described_class.resolve("owner")).to equal(described_class::OWNER)
    expect(described_class.resolve("branch_manager")).to equal(described_class::BRANCH_MANAGER)
    expect(described_class.resolve("staff")).to equal(described_class::STAFF)
  end

  it "rejects unknown, implicit, and directly constructed roles" do
    [ "regional_manager", "manager", "Owner", :owner, nil ].each do |candidate|
      expect(described_class.resolve(candidate)).to be_nil
    end

    expect { described_class.new("owner") }.to raise_error(NoMethodError)
    expect { described_class.allocate }.to raise_error(NoMethodError)
    expect { described_class::OWNER.dup }.to raise_error(TypeError)
    expect { described_class::OWNER.clone }.to raise_error(TypeError)
    expect { Class.new(described_class) }.to raise_error(TypeError)
    expect(described_class.all).to be_frozen
    expect(described_class.all).to all(be_frozen)
  end
end

RSpec.describe Identity::Domain::Policies::PosCapabilityPolicy do
  subject(:policy) { described_class.new }

  let(:capability_class) { Identity::Domain::ValueObjects::PosCapability }
  let(:role_class) { Identity::Domain::ValueObjects::RoleCode }

  it "matches every approved role, capability, scope, and Session-MFA matrix scenario" do
    staff_expected = {
      "pos.catalog.menu.read" => described_class::ALLOW_IN_POLICY,
      "pos.catalog.availability.read" => described_class::ALLOW_IN_POLICY,
      "pos.catalog.availability.manage" => described_class::DENY,
      "pos.orders.read" => described_class::ALLOW_IN_POLICY,
      "pos.orders.create" => described_class::ALLOW_IN_POLICY,
      "pos.orders.update" => described_class::ALLOW_IN_POLICY,
      "pos.orders.confirm" => described_class::ALLOW_IN_POLICY,
      "pos.orders.hold" => described_class::ALLOW_IN_POLICY,
      "pos.orders.exceptions.read" => described_class::ALLOW_IN_POLICY,
      "pos.orders.cancel" => described_class::ALLOW_IN_POLICY,
      "pos.orders.cancel.approve" => described_class::DENY,
      "pos.orders.exceptions.close" => described_class::DENY,
      "pos.payments.read" => described_class::ALLOW_IN_POLICY,
      "pos.payments.cash.confirm" => described_class::ALLOW_IN_POLICY,
      "pos.payments.evidence.submit" => described_class::ALLOW_IN_POLICY,
      "pos.payments.bank.observe" => described_class::DENY,
      "pos.payments.review.read" => described_class::DENY,
      "pos.payments.reconciliation.approve" => described_class::DENY,
      "pos.payments.refund.request" => described_class::DENY,
      "pos.payments.refund.approve" => described_class::DENY,
      "pos.payments.refund.execute" => described_class::DENY,
      "pos.cash.sessions.read" => described_class::ALLOW_IN_POLICY,
      "pos.cash.sessions.open" => described_class::ALLOW_IN_POLICY,
      "pos.cash.sessions.count" => described_class::ALLOW_IN_POLICY,
      "pos.cash.sessions.handover" => described_class::ALLOW_IN_POLICY,
      "pos.cash.sessions.close" => described_class::DENY,
      "pos.cash.sessions.force_close" => described_class::DENY,
      "pos.cash.discrepancies.dispose" => described_class::DENY,
      "pos.cash.movements.authorize" => described_class::DENY,
      "pos.cash.movements.execute" => described_class::ALLOW_IN_POLICY,
      "pos.preparation.dispatch.read" => described_class::ALLOW_IN_POLICY,
      "pos.preparation.dispatch.recover" => described_class::DENY,
      "pos.preparation.dispatch.retry" => described_class::DENY,
      "pos.preparation.work.read" => described_class::ALLOW_IN_POLICY,
      "pos.preparation.work.execute" => described_class::ALLOW_IN_POLICY,
      "pos.preparation.handoff.read" => described_class::ALLOW_IN_POLICY,
      "pos.preparation.handoff.execute" => described_class::ALLOW_IN_POLICY,
      "pos.print_jobs.read" => described_class::ALLOW_IN_POLICY,
      "pos.print_jobs.execute" => described_class::ALLOW_IN_POLICY,
      "pos.preparation.remakes.read" => described_class::ALLOW_IN_POLICY,
      "pos.preparation.remakes.request" => described_class::ALLOW_IN_POLICY,
      "pos.preparation.remakes.approve" => described_class::DENY,
      "pos.preparation.remakes.execute" => described_class::ALLOW_IN_POLICY,
      "pos.reporting.daily_close.read" => described_class::DENY,
      "pos.reporting.daily_close.prepare" => described_class::DENY,
      "pos.reporting.daily_close.finalize" => described_class::DENY,
      "pos.inventory.read" => described_class::ALLOW_IN_POLICY,
      "pos.inventory.record" => described_class::ALLOW_IN_POLICY,
      "pos.inventory.manage" => described_class::DENY,
      "pos.inventory.approve" => described_class::DENY,
      "pos.inventory.cost.read" => described_class::DENY,
      "pos.customers.read" => described_class::ALLOW_IN_POLICY,
      "pos.customers.register" => described_class::ALLOW_IN_POLICY,
      "pos.customers.associate" => described_class::ALLOW_IN_POLICY,
      "pos.customers.service" => described_class::ALLOW_IN_POLICY,
      "pos.customers.manage" => described_class::DENY,
      "pos.loyalty.read" => described_class::ALLOW_IN_POLICY,
      "pos.loyalty.redeem" => described_class::ALLOW_IN_POLICY,
      "pos.loyalty.adjust.request" => described_class::DENY,
      "pos.loyalty.adjust.approve" => described_class::DENY
    }
    scenarios = [
      [ "owner organization without MFA", role_class::OWNER, described_class::ORGANIZATION_SCOPE, false, :none ],
      [ "owner organization with MFA", role_class::OWNER, described_class::ORGANIZATION_SCOPE, true, :all ],
      [ "owner exact Branch without MFA", role_class::OWNER, described_class::EXACT_BRANCH_SCOPE, false, :none ],
      [ "owner exact Branch with MFA", role_class::OWNER, described_class::EXACT_BRANCH_SCOPE, true, :none ],
      [ "owner wrong Branch without MFA", role_class::OWNER, :wrong_branch, false, :none ],
      [ "owner wrong Branch with MFA", role_class::OWNER, :wrong_branch, true, :none ],
      [ "owner missing scope without MFA", role_class::OWNER, nil, false, :none ],
      [ "owner missing scope with MFA", role_class::OWNER, nil, true, :none ],
      [
        "manager exact Branch without MFA", role_class::BRANCH_MANAGER,
        described_class::EXACT_BRANCH_SCOPE, false, :none
      ],
      [ "manager exact Branch with MFA", role_class::BRANCH_MANAGER, described_class::EXACT_BRANCH_SCOPE, true, :all ],
      [
        "manager organization without MFA", role_class::BRANCH_MANAGER,
        described_class::ORGANIZATION_SCOPE, false, :none
      ],
      [ "manager organization with MFA", role_class::BRANCH_MANAGER, described_class::ORGANIZATION_SCOPE, true, :none ],
      [ "manager wrong Branch without MFA", role_class::BRANCH_MANAGER, :wrong_branch, false, :none ],
      [ "manager wrong Branch with MFA", role_class::BRANCH_MANAGER, :wrong_branch, true, :none ],
      [ "manager missing scope without MFA", role_class::BRANCH_MANAGER, nil, false, :none ],
      [ "manager missing scope with MFA", role_class::BRANCH_MANAGER, nil, true, :none ],
      [ "staff exact Branch without MFA", role_class::STAFF, described_class::EXACT_BRANCH_SCOPE, false, :staff ],
      [ "staff exact Branch with MFA", role_class::STAFF, described_class::EXACT_BRANCH_SCOPE, true, :staff ],
      [ "staff organization without MFA", role_class::STAFF, described_class::ORGANIZATION_SCOPE, false, :none ],
      [ "staff organization with MFA", role_class::STAFF, described_class::ORGANIZATION_SCOPE, true, :none ],
      [ "staff wrong Branch without MFA", role_class::STAFF, :wrong_branch, false, :none ],
      [ "staff wrong Branch with MFA", role_class::STAFF, :wrong_branch, true, :none ],
      [ "staff missing scope without MFA", role_class::STAFF, nil, false, :none ],
      [ "staff missing scope with MFA", role_class::STAFF, nil, true, :none ]
    ]

    scenarios.each do |name, role, scope, session_mfa_satisfied, permission_set|
      capability_class.all.each do |capability|
        expected = case permission_set
        when :all then described_class::ALLOW_IN_POLICY
        when :staff then staff_expected.fetch(capability.value)
        else described_class::DENY
        end
        actual = policy.evaluate(
          capability: capability,
          role: role,
          scope: scope,
          session_mfa_satisfied: session_mfa_satisfied,
          action_level_step_up_required: false
        )

        expect(actual).to equal(expected), "#{name}: #{capability.value}"
      end
    end
  end

  it "requires a distinct satisfied action step-up for the approved sensitive capability set" do
    sensitive = capability_class.all.select { |capability| policy.sensitive_capability?(capability) }
    expect(sensitive.map(&:value)).to contain_exactly(
      "pos.orders.cancel.approve", "pos.orders.exceptions.close",
      "pos.payments.bank.observe", "pos.payments.reconciliation.approve",
      "pos.payments.refund.approve", "pos.payments.refund.execute",
      "pos.cash.sessions.force_close", "pos.cash.discrepancies.dispose",
      "pos.cash.movements.authorize", "pos.preparation.remakes.approve",
      "pos.reporting.daily_close.finalize", "pos.inventory.approve",
      "pos.customers.manage", "pos.loyalty.adjust.approve"
    )

    sensitive.each do |capability|
      expect(policy.evaluate(
        capability:, role: role_class::OWNER, scope: described_class::ORGANIZATION_SCOPE,
        session_mfa_satisfied: true, action_level_step_up_required: true,
        action_level_step_up_satisfied: false
      )).to equal(described_class::DENY)
      expect(policy.evaluate(
        capability:, role: role_class::OWNER, scope: described_class::ORGANIZATION_SCOPE,
        session_mfa_satisfied: true, action_level_step_up_required: true,
        action_level_step_up_satisfied: true
      )).to equal(described_class::ALLOW_IN_POLICY)
    end

    activation_outcomes = capability_class.all.map do |capability|
      policy.activation_outcome(capability: capability)
    end

    expect(activation_outcomes).to all(equal(described_class::NOT_IMPLEMENTED))
    expect(described_class::ALLOW_IN_POLICY.value).to eq("ALLOW_IN_POLICY")
    expect(described_class::DENY.value).to eq("DENY")
    expect(described_class::NOT_IMPLEMENTED.value).to eq("NOT_IMPLEMENTED")
    expect { described_class::Outcome.new("ALLOW_IN_POLICY") }.to raise_error(NoMethodError)
  end

  it "denies forged, copied, subclassed, and equality-impersonating authority evidence" do
    forged_capability = capability_class.__send__(:allocate)
    forged_role = role_class.__send__(:allocate)
    equality_impostor = Object.new
    equality_impostor.define_singleton_method(:==) { |_other| true }
    equality_impostor.define_singleton_method(:equal?) { |_other| true }

    defaults = {
      capability: capability_class::ORDERS_READ,
      role: role_class::OWNER,
      scope: described_class::ORGANIZATION_SCOPE,
      session_mfa_satisfied: false,
      action_level_step_up_required: false
    }
    invalid_inputs = [
      { capability: forged_capability },
      { role: forged_role },
      { scope: equality_impostor },
      { session_mfa_satisfied: equality_impostor },
      { action_level_step_up_required: equality_impostor }
    ]

    expect(invalid_inputs.map { |input| policy.evaluate(**defaults.merge(input)) })
      .to all(equal(described_class::DENY))
    expect(policy.activation_outcome(capability: forged_capability))
      .to equal(described_class::DENY)
  end

  it "fails closed for cross-type, unknown, missing, and unavailable inputs" do
    self_session_capability =
      Identity::Application::Contracts::CapabilityIdentifier::SESSION_READ_SELF
    duck_typed_capability = Data.define(:value).new("pos.orders.read")

    invalid_inputs = [
      { capability: "pos.orders.read" },
      { capability: self_session_capability },
      { capability: duck_typed_capability },
      { capability: nil },
      { role: "owner" },
      { role: nil },
      { scope: nil },
      { scope: :wrong_branch },
      { scope: :ambiguous },
      { scope: :inconsistent },
      { scope: :unavailable },
      { scope: nil, action_level_step_up_required: true },
      { session_mfa_satisfied: nil },
      { session_mfa_satisfied: :unavailable },
      { action_level_step_up_required: nil }
    ]

    defaults = {
      capability: capability_class::ORDERS_READ,
      role: role_class::OWNER,
      scope: described_class::ORGANIZATION_SCOPE,
      session_mfa_satisfied: false,
      action_level_step_up_required: false
    }

    outcomes = invalid_inputs.map do |invalid_input|
      policy.evaluate(**defaults.merge(invalid_input))
    end

    expect(outcomes).to all(equal(described_class::DENY))
    expect(policy.activation_outcome(capability: "pos.orders.read"))
      .to equal(described_class::DENY)
  end
end
