class BranchOnboardingService
  REQUIRED_SETTINGS = %w[service_mode opening_time closing_time].freeze

  def initialize(directory: OrganizationPlatformDirectoryComposition.use_case)
    @directory = directory
  end

  def create(branch:, actor_type:, actor_id:, now: Time.current)
    validate_actor_type!(actor_type)
    record = Organization::Infrastructure::Persistence::BranchOperationalProfileRecord.create!(
      id: SecureRandom.uuid,
      branch_id: branch.id,
      organization_id: branch.organization_id,
      brand_id: branch.brand_id,
      onboarding_status: "configuring",
      prerequisites: default_prerequisites,
      operational_settings: {},
      created_by_actor_type: actor_type,
      created_by_actor_id: actor_id,
      updated_by_actor_type: actor_type,
      updated_by_actor_id: actor_id,
      created_at: now,
      updated_at: now
    )
    view(record)
  end

  def list(brand_id:, organization_id: nil)
    scope = Organization::Infrastructure::Persistence::BranchOperationalProfileRecord
      .where(brand_id: brand_id).order(:created_at, :id)
    scope = scope.where(organization_id: organization_id) if organization_id.present?
    scope.map { |record| refresh_view(record) }
  end

  def manager_assignment_allowed?(branch_id:, brand_id:, organization_id:)
    Organization::Infrastructure::Persistence::BranchOperationalProfileRecord.exists?(
      branch_id: branch_id, brand_id: brand_id, organization_id: organization_id,
      onboarding_status: %w[configuring ready suspended]
    )
  end

  def configure(branch_id:, brand_id:, actor_type:, actor_id:, settings:, expected_version:, now: Time.current)
    validate_actor_type!(actor_type)
    record = profile!(branch_id, brand_id, lock: true)
    ensure_version!(record, expected_version)
    allowed = settings.stringify_keys.slice(*REQUIRED_SETTINGS)
    unless allowed.keys.sort == REQUIRED_SETTINGS.sort &&
        allowed.values.all? { |value| value.to_s.strip.present? && value.to_s.length <= 80 }
      raise ArgumentError, "Branch operating settings are incomplete"
    end
    prerequisites = evaluate_prerequisites(record, settings: allowed)
    record.update!(
      onboarding_status: prerequisites.values.all? ? "ready" : "configuring",
      operational_settings: allowed,
      prerequisites: prerequisites,
      updated_by_actor_type: actor_type,
      updated_by_actor_id: actor_id,
      updated_at: now
    )
    view(record)
  end

  def activate(branch_id:, brand_id:, actor_type:, actor_id:, expected_version:, now: Time.current)
    validate_actor_type!(actor_type)
    record = profile!(branch_id, brand_id, lock: true)
    ensure_version!(record, expected_version)
    prerequisites = evaluate_prerequisites(record, settings: record.operational_settings)
    raise ArgumentError, "Branch onboarding prerequisites are not satisfied" unless prerequisites.values.all?
    directory.transition_branch(id: record.branch_id, status: "active")
    record.update!(
      onboarding_status: "active",
      prerequisites: prerequisites,
      activated_at: now,
      suspended_at: nil,
      updated_by_actor_type: actor_type,
      updated_by_actor_id: actor_id,
      updated_at: now
    )
    view(record)
  end

  def suspend(branch_id:, brand_id:, actor_type:, actor_id:, expected_version:, now: Time.current)
    validate_actor_type!(actor_type)
    record = profile!(branch_id, brand_id, lock: true)
    ensure_version!(record, expected_version)
    directory.transition_branch(id: record.branch_id, status: "suspended")
    record.update!(
      onboarding_status: "suspended",
      suspended_at: now,
      updated_by_actor_type: actor_type,
      updated_by_actor_id: actor_id,
      updated_at: now
    )
    view(record)
  end

  private

  attr_reader :directory

  def profile!(branch_id, brand_id, lock:)
    scope = Organization::Infrastructure::Persistence::BranchOperationalProfileRecord
    scope = scope.lock if lock
    scope.find_by!(branch_id: branch_id, brand_id: brand_id)
  end

  def refresh_view(record)
    next_prerequisites = evaluate_prerequisites(record, settings: record.operational_settings)
    view(record).merge(prerequisites: next_prerequisites, ready: next_prerequisites.values.all?)
  end

  def evaluate_prerequisites(record, settings:)
    now = Time.current
    legacy_manager_assigned = Identity::Infrastructure::Persistence::RoleAssignmentRecord.where(
      organization_id: record.organization_id,
      brand_id: record.brand_id,
      branch_id: record.branch_id,
      role_code: "branch_manager",
      terminated_at: nil
    ).where(effective_from: ..now)
      .where("effective_until IS NULL OR effective_until > ?", now).exists?
    target_manager_assigned = AccessControl::Infrastructure::Persistence::WorkforceBranchMembershipRecord
      .joins(:user)
      .where(
        brand_id: record.brand_id,
        branch_id: record.branch_id,
        status: "active",
        users: { classification: "manager", status: "active" }
      ).exists?
    published_menu = Catalog::Infrastructure::Persistence::BranchMenuRecord.where(
      organization_id: record.organization_id,
      brand_id: record.brand_id,
      branch_id: record.branch_id,
      publication_status: "published"
    ).exists?
    availability = Catalog::Infrastructure::Persistence::BranchAssortmentRecord.where(
      organization_id: record.organization_id,
      brand_id: record.brand_id,
      branch_id: record.branch_id,
      included: true
    ).exists?
    {
      "operational_settings_configured" => REQUIRED_SETTINGS.all? { |key| settings[key].to_s.present? },
      "branch_manager_assigned" => legacy_manager_assigned || target_manager_assigned,
      "catalog_published" => published_menu,
      "local_availability_configured" => availability
    }
  end

  def default_prerequisites
    {
      "operational_settings_configured" => false,
      "branch_manager_assigned" => false,
      "catalog_published" => false,
      "local_availability_configured" => false
    }
  end

  def ensure_version!(record, expected)
    return if record.lock_version == Integer(expected)
    raise ArgumentError, "Branch onboarding profile changed"
  end

  def validate_actor_type!(value)
    raise ArgumentError, "Unsupported Branch onboarding actor" unless %w[brand_owner platform_root].include?(value)
  end

  def view(record)
    {
      id: record.id,
      branch_id: record.branch_id,
      organization_id: record.organization_id,
      brand_id: record.brand_id,
      onboarding_status: record.onboarding_status,
      prerequisites: record.prerequisites,
      operational_settings: record.operational_settings,
      activated_at: record.activated_at,
      suspended_at: record.suspended_at,
      version: record.lock_version,
      ready: record.prerequisites.values.all?
    }
  end
end
