class PlatformTargetAdministrationDirectory
  include Platform::Administration::Application::Ports::TargetAdministrationDirectory

  Brand = BrandManagement::Infrastructure::Persistence::BrandRecord
  Owner = Identity::Infrastructure::Persistence::OwnerIdentityRecord
  OwnerAssignment = Identity::Infrastructure::Persistence::OwnerBrandAssignmentRecord
  Root = Identity::Infrastructure::Persistence::PlatformRootIdentityRecord

  def assignments_for_brand(brand_id:)
    OwnerAssignment.where(brand_id:).includes(:owner_identity).order(:assigned_at)
  end

  def available_owners
    Owner.left_outer_joins(:brand_assignment)
      .where(owner_brand_assignments: { id: nil }, status: "active")
      .order(:owner_code)
  end

  def create_brand(name:, slug:)
    Brand.create!(name:, slug:, platform_status: "active")
  end

  def create_owner(owner_code:, display_name:, password:)
    Owner.create!(
      owner_code:,
      display_name:,
      password:,
      password_confirmation: password,
      password_changed_at: Time.current,
      status: "active",
      activated_at: Time.current
    )
  end

  def assign_owner(brand_id:, owner_identity_id:, assigned_by_id:)
    brand = Brand.lock.find_by(id: brand_id, platform_status: "active")
    owner = Owner.lock.find_by(id: owner_identity_id, status: "active")
    return unless brand && owner
    return :already_assigned if owner.brand_assignment

    OwnerAssignment.create!(
      owner_identity: owner,
      brand:,
      status: "active",
      assigned_at: Time.current,
      assigned_by_type: "platform_root",
      assigned_by_id:
    )
  end

  def owners(brand_id: nil, limit:)
    scope = Owner.includes(:brand_assignment).order(:owner_code)
    scope = scope.joins(:brand_assignment).where(owner_brand_assignments: { brand_id: }) if brand_id
    scope.limit(limit)
  end

  def root_identity(id:)
    Root.includes(:recovery_credentials, :authentication_sessions).find(id)
  end
end
