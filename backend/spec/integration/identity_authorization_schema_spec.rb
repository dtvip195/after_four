require "rails_helper"

RSpec.describe "Identity authorization database controls" do
  let(:organization) { create(:organization_record) }
  let(:brand) { create(:brand_record, organization: organization) }
  let(:branch) { create(:branch_record, brand: brand) }
  let(:approver) { create(:identity_user_record, organization_id: organization.id) }
  let(:user) { create(:identity_user_record, organization_id: organization.id) }
  let(:now) { Time.utc(2026, 12, 1, 3, 0, 0) }

  it "rejects self-approved or cross-scope authority and preserves rows against delete and truncate" do
    approval_user = approver
    target_user = user
    target_organization = organization
    target_brand = brand
    target_branch = branch

    expect do
      ActiveRecord::Base.transaction(requires_new: true) do
        Identity::Infrastructure::Persistence::RoleAssignmentRecord.create!(
          user_id: target_user.id,
          organization_id: target_organization.id,
          brand_id: target_brand.id,
          branch_id: target_branch.id,
          role_code: "staff",
          effective_from: now,
          owner_approval_reference: SecureRandom.uuid,
          approved_by_user_id: target_user.id
        )
      end
    end.to raise_error(ActiveRecord::StatementInvalid, /no_self_approval/)

    record = Identity::Infrastructure::Persistence::RoleAssignmentRecord.create!(
      user_id: target_user.id,
      organization_id: target_organization.id,
      brand_id: target_brand.id,
      branch_id: target_branch.id,
      role_code: "staff",
      effective_from: now,
      owner_approval_reference: SecureRandom.uuid,
      approved_by_user_id: approval_user.id
    )

    expect do
      ActiveRecord::Base.transaction(requires_new: true) { record.delete }
    end.to raise_error(ActiveRecord::StatementInvalid, /history cannot be deleted/)
    expect do
      ActiveRecord::Base.transaction(requires_new: true) do
        ActiveRecord::Base.connection.execute("TRUNCATE public.role_assignments")
      end
    end.to raise_error(ActiveRecord::StatementInvalid, /cannot be truncated/)
  end

  it "rolls back lifecycle revocation with the enclosing transaction" do
    identity = Identity::Application::Contracts::AuthenticatedIdentity.new(
      user_id: user.id,
      organization_id: organization.id
    )
    issued = Identity::Infrastructure::Adapters::ActiveRecordSessionStore.new.issue(
      identity: identity,
      now: now
    )

    expect do
      Identity::Infrastructure::Persistence::UserRecord.transaction do
        user.update!(status: "deactivated")
        raise ActiveRecord::Rollback
      end
    end.not_to change { user.reload.status }

    session = Identity::Infrastructure::Persistence::AuthenticationSessionRecord.find(issued.actor.session_id)
    expect(session.revoked_at).to be_nil
  end
end
