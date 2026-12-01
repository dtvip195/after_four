require "rails_helper"

RSpec.describe "Identity authorization evidence persistence" do
  let(:organization) { create(:organization_record) }
  let(:brand) { create(:brand_record, organization: organization) }
  let(:branch) { create(:branch_record, brand: brand) }
  let(:approver) { create(:identity_user_record, organization_id: organization.id) }
  let(:user) { create(:identity_user_record, organization_id: organization.id) }
  let(:employee) do
    Workforce::Infrastructure::Persistence::EmployeeRecord.create!(organization_id: organization.id)
  end
  let(:evaluated_at) { Time.utc(2026, 12, 1, 2, 0, 0) }

  it "resolves one exact effective Role Assignment and fails closed on overlapping scope evidence" do
    record = Identity::Infrastructure::Persistence::RoleAssignmentRecord.create!(
      user_id: user.id,
      organization_id: organization.id,
      brand_id: brand.id,
      branch_id: branch.id,
      role_code: "staff",
      effective_from: evaluated_at - 1.hour,
      owner_approval_reference: SecureRandom.uuid,
      approved_by_user_id: approver.id
    )
    reader = Identity::Infrastructure::Adapters::ActiveRecordRoleAssignmentReader.new

    result = reader.call(
      user_id: user.id,
      organization_id: organization.id,
      branch_id: branch.id,
      evaluated_at: evaluated_at
    )

    expect(result).to be_found
    expect(result.evidence.id).to eq(record.id)
    expect(result.evidence.role_code).to equal(Identity::Domain::ValueObjects::RoleCode::STAFF)

    owner = Identity::Infrastructure::Persistence::RoleAssignmentRecord.new(
      user_id: user.id,
      organization_id: organization.id,
      role_code: "owner",
      effective_from: evaluated_at - 30.minutes,
      owner_approval_reference: SecureRandom.uuid,
      approved_by_user_id: approver.id
    )
    expect { owner.save! }.not_to raise_error

    expect(reader.call(
      user_id: user.id,
      organization_id: organization.id,
      branch_id: branch.id,
      evaluated_at: evaluated_at
    )).to be_inconsistent
  end

  it "resolves one effective User–Employee Link and treats termination as a historical end" do
    record = Identity::Infrastructure::Persistence::UserEmployeeLinkRecord.create!(
      user_id: user.id,
      employee_id: employee.id,
      organization_id: organization.id,
      effective_from: evaluated_at - 1.hour,
      owner_approval_reference: SecureRandom.uuid,
      approved_by_user_id: approver.id
    )
    reader = Identity::Infrastructure::Adapters::ActiveRecordUserEmployeeLinkReader.new

    expect(reader.call(
      user_id: user.id,
      organization_id: organization.id,
      evaluated_at: evaluated_at
    )).to be_found

    record.update!(
      terminated_at: evaluated_at + 1.minute,
      termination_approval_reference: SecureRandom.uuid,
      terminated_by_user_id: approver.id
    )

    expect(reader.call(
      user_id: user.id,
      organization_id: organization.id,
      evaluated_at: evaluated_at + 2.minutes
    )).to be_absent
    expect { record.destroy! }.to raise_error(ActiveRecord::StatementInvalid, /history cannot be deleted/)
  end

  it "binds MFA assurance to the exact Session, action, Organization scope, and validity window" do
    identity = Identity::Application::Contracts::AuthenticatedIdentity.new(
      user_id: user.id,
      organization_id: organization.id
    )
    issued = Identity::Infrastructure::Adapters::ActiveRecordSessionStore.new.issue(
      identity: identity,
      now: evaluated_at
    )
    assurance = Identity::Infrastructure::Persistence::SessionMfaAssuranceRecord.create!(
      session_id: issued.actor.session_id,
      user_id: user.id,
      organization_id: organization.id,
      branch_id: nil,
      action_code: "pos.orders.create",
      factor_class: "test",
      verified_at: evaluated_at,
      expires_at: evaluated_at + 5.minutes,
      created_at: evaluated_at,
      updated_at: evaluated_at
    )
    reader = Identity::Infrastructure::Adapters::ActiveRecordSessionMfaAssurance.new

    satisfied = reader.call(
      user_id: user.id,
      session_id: issued.actor.session_id,
      organization_id: organization.id,
      branch_id: branch.id,
      action_code: "pos.orders.create",
      organization_scoped: true,
      evaluated_at: evaluated_at + 1.minute
    )

    expect(satisfied).to be_satisfied
    expect(satisfied.evidence).to have_attributes(
      user_id: user.id,
      session_id: issued.actor.session_id,
      organization_id: organization.id,
      branch_id: nil,
      action_code: "pos.orders.create",
      verified_at: evaluated_at,
      expires_at: evaluated_at + 5.minutes,
      invalidated_at: nil
    )
    expect(satisfied.evidence).to be_organization_scoped
    expect(satisfied.evidence.assurance_reference.value).to eq(assurance.id)
    expect(satisfied.evidence).to be_frozen
    expect(reader.call(
      user_id: user.id,
      session_id: issued.actor.session_id,
      organization_id: organization.id,
      branch_id: branch.id,
      action_code: "pos.orders.confirm",
      organization_scoped: true,
      evaluated_at: evaluated_at + 1.minute
    )).to be_insufficient
    expect(reader.call(
      user_id: user.id,
      session_id: issued.actor.session_id,
      organization_id: organization.id,
      branch_id: branch.id,
      action_code: "pos.orders.create",
      organization_scoped: true,
      evaluated_at: evaluated_at + 5.minutes
    )).to be_insufficient
  end
end
