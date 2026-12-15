require "json"
require "digest"

abort("Catalog E2E seed is forbidden in production") if Rails.env.production?

password = "playwright catalog password"
directory = OrganizationPlatformDirectoryComposition.use_case
brand = Organization::Infrastructure::Persistence::BrandRecord.find_by(slug: "af-playwright")
unless brand
  created = PlatformAdministrationPersistenceComposition.transaction_boundary.call do
    directory.create_brand(
      id: SecureRandom.uuid,
      organization_id: SecureRandom.uuid,
      name: "AF Playwright",
      slug: "af-playwright",
      organization_name: "AFTER FOUR Playwright"
    )
  end
  brand = Organization::Infrastructure::Persistence::BrandRecord.find(created.id)
end
organization = Organization::Infrastructure::Persistence::OrganizationRecord.find_by!(
  id: brand.organization_id,
  brand_id: brand.id
)
find_or_create_branch = lambda do |name|
  existing = Organization::Infrastructure::Persistence::BranchRecord.find_by(
    brand_id: brand.id,
    organization_id: organization.id,
    name:
  )
  next existing if existing

  created = directory.create_branch(
    brand_id: brand.id,
    organization_id: organization.id,
    name:,
    timezone_name: "Asia/Ho_Chi_Minh"
  )
  Organization::Infrastructure::Persistence::BranchRecord.find(created.id)
end
branch = find_or_create_branch.call("Playwright Branch")
other_branch = find_or_create_branch.call("Playwright Other Branch")
approver = Identity::Infrastructure::Persistence::UserRecord.find_or_initialize_by(
  organization_id: organization.id,
  username: "catalog-e2e-approver"
)
approver.assign_attributes(status: "active", failed_attempts: 0, locked_at: nil)
approver.password = password
approver.password_confirmation = password
approver.save!
owner = Identity::Infrastructure::Persistence::UserRecord.find_or_initialize_by(
  organization_id: organization.id,
  username: "catalog-e2e-owner"
)
owner.assign_attributes(status: "active", failed_attempts: 0, locked_at: nil)
owner.password = password
owner.password_confirmation = password
owner.save!
reviewer = Identity::Infrastructure::Persistence::UserRecord.find_or_initialize_by(
  organization_id: organization.id,
  username: "catalog-e2e-reviewer"
)
reviewer.assign_attributes(status: "active", failed_attempts: 0, locked_at: nil)
reviewer.password = password
reviewer.password_confirmation = password
reviewer.save!
Identity::Infrastructure::Persistence::RoleAssignmentRecord.find_or_create_by!(
  user_id: owner.id,
  organization_id: organization.id,
  role_code: "owner",
  branch_id: nil,
  terminated_at: nil
) do |record|
  record.effective_from = 1.hour.ago
  record.owner_approval_reference = SecureRandom.uuid
  record.approved_by_user_id = approver.id
end
Identity::Infrastructure::Persistence::RoleAssignmentRecord.find_or_create_by!(
  user_id: reviewer.id,
  organization_id: organization.id,
  role_code: "owner",
  branch_id: nil,
  terminated_at: nil
) do |record|
  record.effective_from = 1.hour.ago
  record.owner_approval_reference = SecureRandom.uuid
  record.approved_by_user_id = approver.id
end

staff = Identity::Infrastructure::Persistence::UserRecord.find_or_initialize_by(
  organization_id: organization.id,
  username: "catalog-e2e-staff"
)
staff.assign_attributes(status: "active", failed_attempts: 0, locked_at: nil)
staff.password = password
staff.password_confirmation = password
staff.save!
unassigned_staff = Identity::Infrastructure::Persistence::UserRecord.find_or_initialize_by(
  organization_id: organization.id,
  username: "catalog-e2e-unassigned"
)
unassigned_staff.assign_attributes(status: "active", failed_attempts: 0, locked_at: nil)
unassigned_staff.password = password
unassigned_staff.password_confirmation = password
unassigned_staff.save!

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
    .find_or_initialize_by(user_id: user.id, branch_id: branch.id, status: "active")
  membership.assign_attributes(
    brand_id: brand.id,
    permission_profile_revision_id: revision.id,
    assigned_at: membership.assigned_at || Time.current,
    assigned_by_owner_identity_id: permission_owner.id
  )
  membership.save!
end
assign_permission_profile.call(user: owner, revision: full_revision)
assign_permission_profile.call(user: reviewer, revision: full_revision)
assign_permission_profile.call(user: staff, revision: staff_revision)

Identity::Infrastructure::Persistence::RoleAssignmentRecord.find_or_create_by!(
  user_id: staff.id,
  organization_id: organization.id,
  brand_id: brand.id,
  branch_id: branch.id,
  role_code: "staff",
  terminated_at: nil
) do |record|
  record.effective_from = 1.hour.ago
  record.owner_approval_reference = SecureRandom.uuid
  record.approved_by_user_id = approver.id
end
employee_link = Identity::Infrastructure::Persistence::UserEmployeeLinkRecord.find_by(
  user_id: staff.id,
  organization_id: organization.id,
  terminated_at: nil
)
unless employee_link
  employee = Workforce::Infrastructure::Persistence::EmployeeRecord.create!(organization_id: organization.id)
  employee_link = Identity::Infrastructure::Persistence::UserEmployeeLinkRecord.create!(
    user_id: staff.id,
    employee_id: employee.id,
    organization_id: organization.id,
    effective_from: 1.hour.ago,
    owner_approval_reference: SecureRandom.uuid,
    approved_by_user_id: approver.id
  )
end
Workforce::Infrastructure::Persistence::EmployeeBranchAssignmentRecord.find_or_create_by!(
  organization_id: organization.id,
  employee_id: employee_link.employee_id,
  branch_id: branch.id,
  terminated_at: nil
) do |record|
  record.brand_id = brand.id
  record.assignment_kind = "primary"
  record.effective_from = 1.hour.ago
  record.reason = "Playwright Staff POS acceptance"
  record.owner_approval_reference = SecureRandom.uuid
  record.approved_by_actor_reference = approver.id
end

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
    organization_id: organization.id,
    created_by_actor_id: owner.id,
    creation_request_id: creation_key
  )
  unless price.persisted?
    price.id = SecureRandom.uuid
    amount_minor = 9_007_199_254_740_992 + sequence
    effective_from = 1.day.ago
    canonical_values = [
      amount_minor,
      branch.id,
      brand.id,
      owner.id,
      effective_from.utc.iso8601(6),
      nil,
      organization.id,
      variant.id
    ]
    price.assign_attributes(
      brand_id: brand.id,
      branch_id: branch.id,
      variant_id: variant.id,
      amount_minor:,
      currency_code: "VND",
      lifecycle_status: "draft",
      effective_from:,
      creation_request_fingerprint: Digest::SHA256.hexdigest(
        canonical_values.map { |value| value.nil? ? "<null>" : value.to_s }.join("\u001F")
      ),
      creation_result: {
        "id" => price.id,
        "organization_id" => organization.id,
        "brand_id" => brand.id,
        "branch_id" => branch.id,
        "variant_id" => variant.id,
        "created_by_actor_id" => owner.id,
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
      }
    )
    price.save!
    price.update!(lifecycle_status: "submitted", submitted_at: 2.days.ago)
    price.update!(
      lifecycle_status: "published",
      published_at: 1.day.ago,
      publication_decision_reference: SecureRandom.uuid
    )
  end
  assortment = Catalog::Infrastructure::Persistence::BranchAssortmentRecord.find_or_initialize_by(
    branch_id: branch.id,
    variant_id: variant.id
  )
  assortment.assign_attributes(
    organization_id: organization.id,
    brand_id: brand.id,
    included: true,
    available: true,
    position: sequence
  )
  assortment.save!
  last_product_name = product_name
end

menu = Catalog::Infrastructure::Persistence::BranchMenuRecord.find_or_initialize_by(branch_id: branch.id)
menu.assign_attributes(
  organization_id: organization.id,
  brand_id: brand.id,
  publication_status: "published",
  published_at: Time.now.utc,
  publication_revision: [ menu.publication_revision.to_i, 1 ].max
)
menu.save!

puts "E2E_FIXTURE=#{JSON.generate(
  organization_id: organization.id,
  brand_id: brand.id,
  branch_id: branch.id,
  other_branch_id: other_branch.id,
  username: owner.username,
  reviewer_username: reviewer.username,
  staff_username: staff.username,
  unassigned_username: unassigned_staff.username,
  last_product_name:,
  password:
)}"
