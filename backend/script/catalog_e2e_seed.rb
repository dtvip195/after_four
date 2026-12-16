require "digest"
require "json"

abort("Catalog E2E seed is forbidden in production") if Rails.env.production?

password = "playwright catalog password"
brand = BrandManagement::Infrastructure::Persistence::BrandRecord.find_or_create_by!(
  slug: "af-playwright"
) do |record|
  record.name = "AF Playwright"
  record.platform_status = "active"
end

permission_owner = Identity::Infrastructure::Persistence::OwnerIdentityRecord
  .find_or_initialize_by(owner_code: "catalog-e2e-permission-owner")
permission_owner.assign_attributes(
  display_name: "Catalog E2E Permission Owner",
  status: "active",
  activated_at: permission_owner.activated_at || Time.current
)
permission_owner.password = password
permission_owner.password_confirmation = password
permission_owner.save!
owner_assignment = Identity::Infrastructure::Persistence::OwnerBrandAssignmentRecord
  .find_or_create_by!(owner_identity_id: permission_owner.id) do |record|
    record.brand_id = brand.id
    record.status = "active"
    record.assigned_at = Time.current
    record.assigned_by_type = "system_migration"
    record.assigned_by_id = permission_owner.id
  end
raise "E2E Owner belongs to another Brand" unless owner_assignment.brand_id == brand.id

branch_management = BrandManagement::Application::UseCases::ManageOwnerBrand.new(
  repository: BrandManagement::Infrastructure::Persistence::ActiveRecordOwnerBrandDirectory.new,
  unit_of_work: BrandManagement::Infrastructure::Persistence::ActiveRecordUnitOfWork.new,
  onboarding_registrar: OwnerBranchOnboardingRegistrar.new,
  audit_log: PlatformAdministrationAuditLog.new
)
owner_scope = BrandManagement::Application::Contracts::TrustedOwnerScope.__send__(
  :issue,
  owner_identity_id: permission_owner.id,
  brand_id: brand.id
)
find_or_create_branch = lambda do |name|
  existing = BrandManagement::Infrastructure::Persistence::BranchRecord.find_by(
    brand_id: brand.id,
    name:
  )
  next existing if existing

  result = branch_management.call(
    operation: :create_branch,
    context: owner_scope,
    name:,
    timezone_name: "Asia/Ho_Chi_Minh"
  )
  raise "E2E Branch creation failed: #{result.error_code}" unless result.success?

  BrandManagement::Infrastructure::Persistence::BranchRecord.find(
    result.payload.fetch(:branch).fetch(:id)
  )
end
branch = find_or_create_branch.call("Playwright Branch")
other_branch = find_or_create_branch.call("Playwright Other Branch")

beneficiary_configuration =
  Payments::Infrastructure::Adapters::ActiveRecordBankTransferBeneficiaryConfiguration.new.fetch(
    branch_reference: Payments::Application::Contracts::BranchReference.new(branch.id)
  )
unless beneficiary_configuration.configured?
  PaymentComposition.beneficiary_configuration_administration.configure(
    brand_id: brand.id,
    branch_id: branch.id,
    owner_assignment_id: owner_assignment.id,
    bank_name: "Disposable Test Bank",
    account_holder: "DISPOSABLE TEST BENEFICIARY",
    account_number: "000011112222"
  )
end
beneficiary_configuration =
  Payments::Infrastructure::Adapters::ActiveRecordBankTransferBeneficiaryConfiguration.new.fetch(
    branch_reference: Payments::Application::Contracts::BranchReference.new(branch.id)
  )
raise "E2E bank beneficiary configuration is not readable" unless beneficiary_configuration.configured?

create_user = lambda do |username:, account_name:, classification:|
  user = Identity::Infrastructure::Persistence::UserRecord.find_or_initialize_by(
    brand_id: brand.id,
    username:
  )
  user.assign_attributes(
    account_name:,
    classification:,
    status: "active",
    failed_attempts: 0,
    locked_at: nil
  )
  user.password = password
  user.password_confirmation = password
  user.save!
  user
end

manager = create_user.call(
  username: "catalog-e2e-manager",
  account_name: "Catalog E2E Manager",
  classification: "manager"
)
reviewer = create_user.call(
  username: "catalog-e2e-reviewer",
  account_name: "Catalog E2E Reviewer",
  classification: "manager"
)
staff = create_user.call(
  username: "catalog-e2e-staff",
  account_name: "Catalog E2E Staff",
  classification: "staff"
)
unassigned_staff = create_user.call(
  username: "catalog-e2e-unassigned",
  account_name: "Catalog E2E Unassigned Staff",
  classification: "staff"
)

create_permission_profile = lambda do |name:, description:, capability_codes:, report_grants: []|
  profile = AccessControl::Infrastructure::Persistence::PermissionProfileRecord.find_or_create_by!(
    brand_id: brand.id,
    name:
  ) do |record|
    record.description = description
    record.status = "active"
  end
  profile.update!(description:, status: "active") unless
    profile.description == description && profile.status == "active"

  revision = AccessControl::Infrastructure::Persistence::PermissionProfileRevisionRecord
    .find_or_create_by!(permission_profile_id: profile.id, version: 1) do |record|
      record.brand_id = brand.id
      record.status = "published"
      record.created_by_owner_identity_id = permission_owner.id
      record.published_at = Time.current
    end
  capability_codes.each do |capability_code|
    AccessControl::Infrastructure::Persistence::PermissionGrantRecord.find_or_create_by!(
      permission_profile_revision_id: revision.id,
      capability_code:
    )
  end
  report_grants.each do |grant|
    AccessControl::Infrastructure::Persistence::ReportPermissionGrantRecord.find_or_create_by!(
      permission_profile_revision_id: revision.id,
      **grant
    )
  end
  revision
end

full_revision = create_permission_profile.call(
  name: "Playwright full POS operations",
  description: "Full real-browser operational acceptance permissions",
  capability_codes: AccessControl::Domain::PermissionCatalogue::OPERATIONAL_CAPABILITIES,
  report_grants: [
    { report_category: "sales", period_scope: "daily", branch_scope: "current_branch" },
    { report_category: "inventory_cost", period_scope: "custom", branch_scope: "current_branch" }
  ]
)
staff_revision = create_permission_profile.call(
  name: "Playwright restricted Staff",
  description: "Read-only menu and Order access for negative authorization acceptance",
  capability_codes: %w[pos.catalog.menu.read pos.orders.read]
)

assign_permission_profile = lambda do |user:, revision:|
  membership = AccessControl::Infrastructure::Persistence::WorkforceBranchMembershipRecord
    .find_or_initialize_by(user_id: user.id, branch_id: branch.id)
  membership.assign_attributes(
    brand_id: brand.id,
    permission_profile_revision_id: revision.id,
    status: "active",
    assigned_at: membership.assigned_at || Time.current,
    assigned_by_owner_identity_id: permission_owner.id
  )
  membership.save!
end
assign_permission_profile.call(user: manager, revision: full_revision)
assign_permission_profile.call(user: reviewer, revision: full_revision)
assign_permission_profile.call(user: staff, revision: staff_revision)

ensure_employee_assignment = lambda do |user|
  link = Identity::Infrastructure::Persistence::UserEmployeeLinkRecord.find_by(
    user_id: user.id,
    brand_id: brand.id,
    terminated_at: nil
  )
  unless link
    employee = Workforce::Infrastructure::Persistence::EmployeeRecord.create!(brand_id: brand.id)
    link = Identity::Infrastructure::Persistence::UserEmployeeLinkRecord.create!(
      user_id: user.id,
      employee_id: employee.id,
      brand_id: brand.id,
      effective_from: 1.hour.ago,
      owner_approval_reference: SecureRandom.uuid,
      approved_by_owner_assignment_id: owner_assignment.id
    )
  end
  Workforce::Infrastructure::Persistence::EmployeeBranchAssignmentRecord.find_or_create_by!(
    employee_id: link.employee_id,
    branch_id: branch.id,
    terminated_at: nil
  ) do |record|
    record.brand_id = brand.id
    record.assignment_kind = "primary"
    record.effective_from = 1.hour.ago
    record.reason = "Playwright workforce acceptance"
    record.owner_approval_reference = SecureRandom.uuid
    record.approved_by_actor_reference = owner_assignment.id
  end
end
[ manager, reviewer, staff ].each { |user| ensure_employee_assignment.call(user) }

pagination_category = Catalog::Infrastructure::Persistence::CategoryRecord.find_or_create_by!(
  brand_id: brand.id,
  code: "E2E_PAGINATION"
) do |record|
  record.name = "Playwright Pagination"
  record.position = 0
  record.lifecycle_status = "draft"
end
pagination_category.update!(lifecycle_status: "active") unless pagination_category.lifecycle_status == "active"

last_product_name = nil
55.times do |index|
  sequence = index + 1
  code = format("E2E_PRODUCT_%03d", sequence)
  product_name = format("Paginated Product %03d", sequence)
  product = Catalog::Infrastructure::Persistence::ProductRecord.find_or_create_by!(
    brand_id: brand.id,
    code:
  ) do |record|
    record.category_id = pagination_category.id
    record.name = product_name
    record.lifecycle_status = "draft"
  end
  variant = Catalog::Infrastructure::Persistence::ProductVariantRecord.find_or_create_by!(
    brand_id: brand.id,
    code: "#{code}_VARIANT"
  ) do |record|
    record.product_id = product.id
    record.name = "Regular"
    record.position = sequence
    record.lifecycle_status = "draft"
    record.is_default = false
    record.customer_visible = true
  end
  unless variant.lifecycle_status == "active" && variant.is_default
    variant.update!(lifecycle_status: "active", is_default: true, customer_visible: true)
  end
  product.update!(lifecycle_status: "active") unless product.lifecycle_status == "active"

  creation_key = format("playwright-pagination-price-%03d", sequence)
  price = Catalog::Infrastructure::Persistence::PriceVersionRecord.find_or_initialize_by(
    brand_id: brand.id,
    created_by_actor_id: manager.id,
    creation_request_id: creation_key
  )
  unless price.persisted?
    price.id = SecureRandom.uuid
    amount_minor = 9_007_199_254_740_992 + sequence
    effective_from = 1.day.ago
    normalized = {
      brand_id: brand.id,
      branch_id: branch.id,
      created_by_actor_id: manager.id,
      variant_id: variant.id,
      amount_minor:,
      effective_from:,
      effective_until: nil
    }
    canonical = normalized.sort.map do |_key, value|
      value.is_a?(Time) ? value.utc.iso8601(6) : value
    end
    creation_result = normalized.transform_keys(&:to_s).merge(
      "id" => price.id,
      "creation_request_id" => creation_key,
      "amount_minor" => amount_minor.to_s,
      "currency_code" => "VND",
      "lifecycle_status" => "draft",
      "effective_from" => effective_from.utc.iso8601(6),
      "effective_until" => nil,
      "submitted_at" => nil,
      "published_at" => nil,
      "cancelled_at" => nil,
      "publication_decision_reference" => nil,
      "lock_version" => 0
    )
    price.assign_attributes(
      **normalized.except(:brand_id),
      currency_code: "VND",
      lifecycle_status: "draft",
      creation_request_fingerprint: Digest::SHA256.hexdigest(
        canonical.map { |value| value.nil? ? "<null>" : value.to_s }.join("\u001F")
      ),
      creation_result:
    )
    price.save!
    price.update!(lifecycle_status: "submitted", submitted_at: 2.days.ago)
    price.update!(
      lifecycle_status: "published",
      published_at: 1.day.ago,
      publication_decision_reference: SecureRandom.uuid
    )
  end
  Catalog::Infrastructure::Persistence::BranchAssortmentRecord.find_or_initialize_by(
    branch_id: branch.id,
    variant_id: variant.id
  ).tap do |assortment|
    assortment.assign_attributes(
      brand_id: brand.id,
      included: true,
      available: true,
      position: sequence
    )
    assortment.save!
  end
  last_product_name = product_name
end

Catalog::Infrastructure::Persistence::BranchMenuRecord.find_or_initialize_by(
  branch_id: branch.id
).tap do |menu|
  menu.assign_attributes(
    brand_id: brand.id,
    publication_status: "published",
    published_at: Time.current,
    publication_revision: [ menu.publication_revision.to_i, 1 ].max
  )
  menu.save!
end

onboarding = BranchOnboardingComposition.use_case
profile = onboarding.list(brand_id: brand.id).find { |candidate| candidate.fetch(:branch_id) == branch.id }
raise "E2E Branch onboarding profile is missing" unless profile
unless profile.fetch(:onboarding_status) == "active"
  profile = onboarding.configure(
    branch_id: branch.id,
    brand_id: brand.id,
    actor_type: "brand_owner",
    actor_id: permission_owner.id,
    settings: {
      service_mode: "counter",
      opening_time: "07:00",
      closing_time: "22:00"
    },
    expected_version: profile.fetch(:version)
  )
  profile = onboarding.activate(
    branch_id: branch.id,
    brand_id: brand.id,
    actor_type: "brand_owner",
    actor_id: permission_owner.id,
    expected_version: profile.fetch(:version)
  )
end
raise "E2E Branch activation failed" unless profile.fetch(:onboarding_status) == "active"

puts "E2E_FIXTURE=#{JSON.generate(
  brand_id: brand.id,
  branch_id: branch.id,
  other_branch_id: other_branch.id,
  username: manager.username,
  reviewer_username: reviewer.username,
  staff_username: staff.username,
  unassigned_username: unassigned_staff.username,
  last_product_name:,
  password:
)}"
