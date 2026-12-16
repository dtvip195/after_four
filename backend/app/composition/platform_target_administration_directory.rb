class PlatformTargetAdministrationDirectory
  include Platform::Administration::Application::Ports::TargetAdministrationDirectory

  Brand = BrandManagement::Infrastructure::Persistence::BrandRecord
  Owner = Identity::Infrastructure::Persistence::OwnerIdentityRecord
  OwnerAssignment = Identity::Infrastructure::Persistence::OwnerBrandAssignmentRecord
  Root = Identity::Infrastructure::Persistence::PlatformRootIdentityRecord
  Contract = Platform::Administration::Application::Contracts

  def assignments_for_brand(brand_id:)
    OwnerAssignment.where(brand_id:).includes(:owner_identity).order(:assigned_at)
      .map { |assignment| assignment_snapshot(assignment, include_owner: true) }
  end

  def available_owners
    Owner.left_outer_joins(:brand_assignment)
      .where(owner_brand_assignments: { id: nil }, status: "active")
      .order(:owner_code)
      .map { |owner| owner_snapshot(owner) }
  end

  def create_brand(name:, slug:)
    record = Brand.create!(name:, slug:, platform_status: "active")
    Contract::CreatedTarget.new(id: record.id)
  end

  def create_owner(owner_code:, display_name:, email:, password:)
    record = Owner.create!(
      owner_code:,
      display_name:,
      email:,
      password:,
      password_confirmation: password,
      password_changed_at: Time.current,
      status: "active",
      activated_at: Time.current
    )
    owner_snapshot(record)
  end

  def owners(brand_id: nil, limit:)
    scope = Owner.includes(:brand_assignment).order(:owner_code)
    scope = scope.joins(:brand_assignment).where(owner_brand_assignments: { brand_id: }) if brand_id
    scope.limit(limit).map { |owner| owner_snapshot(owner, include_assignment: true) }
  end

  def root_identity(id:)
    root = Root.includes(:recovery_credentials, :authentication_sessions).find(id)
    Contract::RootIdentitySnapshot.new(
      id: root.id,
      account_identifier: root.account_identifier,
      display_name: root.display_name,
      status: root.status,
      activated_at: root.activated_at,
      security_version: root.security_version,
      authentication_policy_version: root.authentication_policy_version,
      totp_confirmed_at: root.totp_confirmed_at,
      recovery_credentials: root.recovery_credentials.sort_by(&:purpose).map do |credential|
        Contract::RootRecoveryCredentialSnapshot.new(
          purpose: credential.purpose,
          status: credential.status,
          last_used_at: credential.last_used_at,
          revoked_at: credential.revoked_at,
          created_at: credential.created_at
        )
      end.freeze,
      sessions: root.authentication_sessions.sort_by(&:authenticated_at).reverse.map do |session|
        Contract::RootSessionSnapshot.new(
          id: session.id,
          authenticated_at: session.authenticated_at,
          last_seen_at: session.last_seen_at,
          idle_expires_at: session.idle_expires_at,
          absolute_expires_at: session.absolute_expires_at,
          revoked_at: session.revoked_at,
          revocation_reason: session.revocation_reason
        )
      end.freeze
    )
  end

  private

  def owner_snapshot(owner, include_assignment: false)
    Contract::OwnerIdentitySnapshot.new(
      id: owner.id,
      owner_code: owner.owner_code,
      email: owner.email,
      display_name: owner.display_name,
      status: owner.status,
      activated_at: owner.activated_at,
      suspended_at: owner.suspended_at,
      revoked_at: owner.revoked_at,
      assignment: include_assignment && owner.brand_assignment ?
        assignment_snapshot(owner.brand_assignment) : nil
    )
  end

  def assignment_snapshot(assignment, include_owner: false)
    Contract::OwnerAssignmentSnapshot.new(
      id: assignment.id,
      owner_identity_id: assignment.owner_identity_id,
      brand_id: assignment.brand_id,
      status: assignment.status,
      assigned_at: assignment.assigned_at,
      suspended_at: assignment.suspended_at,
      ended_at: assignment.ended_at,
      owner: include_owner ? owner_snapshot(assignment.owner_identity) : nil
    )
  end
end
