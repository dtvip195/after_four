require "rails_helper"

RSpec.describe Identity::Application::UseCases::AcceptOwnerInvitation do
  let(:now) { Time.utc(2026, 12, 16, 12, 0, 0) }
  let(:repository) do
    Identity::Infrastructure::Persistence::ActiveRecordOwnerGovernanceRepository.new(
      brand_directory: IdentityAdministrationComposition.brand_directory
    )
  end
  let(:brand) do
    BrandManagement::Infrastructure::Persistence::BrandRecord.create!(
      name: "Atomic Acceptance Brand",
      slug: "atomic-acceptance-#{SecureRandom.hex(4)}",
      platform_status: "active"
    )
  end
  let(:owner) do
    Identity::Infrastructure::Persistence::OwnerIdentityRecord.create!(
      owner_code: "owner.atomic.#{SecureRandom.hex(4)}",
      display_name: "Atomic Owner",
      email: "atomic-#{SecureRandom.hex(4)}@example.test",
      password: "owner correct horse battery staple",
      password_confirmation: "owner correct horse battery staple",
      password_changed_at: now,
      status: "active",
      activated_at: now
    )
  end

  it "rolls assignment and invitation acceptance back when its required audit cannot persist" do
    token, invitation = create_invitation(expires_at: now + 72.hours)
    audit_log = double("PlatformSecurityAuditLog")
    allow(audit_log).to receive(:append!).and_raise("audit unavailable")
    use_case = described_class.new(repository:, audit_log:, clock: -> { now })

    expect do
      use_case.call(token:, owner_identifier: owner.owner_code,
        password: "owner correct horse battery staple")
    end.to raise_error("audit unavailable")

    expect(invitation.reload).to have_attributes(
      status: "pending",
      accepted_at: nil,
      revoked_at: nil
    )
    expect(Identity::Infrastructure::Persistence::OwnerBrandAssignmentRecord
      .where(owner_identity_id: owner.id)).to be_empty
  end

  it "expires an overdue invitation without creating an assignment or acceptance audit" do
    token, invitation = create_invitation(expires_at: now - 1.second)
    audit_log = double("PlatformSecurityAuditLog", append!: nil)
    use_case = described_class.new(repository:, audit_log:, clock: -> { now })

    result = use_case.call(token:, owner_identifier: owner.owner_code,
      password: "owner correct horse battery staple")

    expect(result).to have_attributes(success?: false, error_code: "invalid_invitation")
    expect(invitation.reload).to have_attributes(status: "expired", revoked_at: now)
    expect(Identity::Infrastructure::Persistence::OwnerBrandAssignmentRecord
      .where(owner_identity_id: owner.id)).to be_empty
    expect(audit_log).not_to have_received(:append!)
  end

  private

  def create_invitation(expires_at:)
    token = SecureRandom.urlsafe_base64(32)
    invitation = Identity::Infrastructure::Persistence::OwnerInvitationRecord.create!(
      brand_id: brand.id,
      owner_identity_id: owner.id,
      email: owner.email,
      token_digest: Digest::SHA256.hexdigest(token),
      status: "pending",
      invited_by_type: "platform_root",
      invited_by_id: SecureRandom.uuid,
      expires_at:
    )
    [ token, invitation ]
  end
end
