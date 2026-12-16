require "rails_helper"

RSpec.describe "Identity authorization database controls" do
  let(:brand) { create(:brand_record) }
  let(:branch) { create(:branch_record, brand: brand) }
  let(:approver) { create(:identity_user_record, brand_id: brand.id) }
  let(:user) { create(:identity_user_record, brand_id: brand.id) }
  let(:now) { Time.utc(2026, 12, 1, 3, 0, 0) }

  it "rolls back lifecycle revocation with the enclosing transaction" do
    issued = Identity::Infrastructure::Adapters::DeviseCredentialAuthenticator.new.call(
      brand_id: brand.id,
      username: user.username,
      password: "correct horse battery staple"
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
