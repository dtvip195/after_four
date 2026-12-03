require "json"

abort("Catalog E2E seed is forbidden in production") if Rails.env.production?

password = "playwright catalog password"
organization = Organization::Infrastructure::Persistence::OrganizationRecord.find_or_create_by!(
  name: "AFTER FOUR Playwright"
)
brand = Organization::Infrastructure::Persistence::BrandRecord.find_or_create_by!(
  organization_id: organization.id,
  name: "AF Playwright"
)
branch = Organization::Infrastructure::Persistence::BranchRecord.find_or_create_by!(
  brand_id: brand.id,
  name: "Playwright Branch"
) do |record|
  record.timezone_name = "Asia/Ho_Chi_Minh"
end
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

puts "E2E_FIXTURE=#{JSON.generate(
  organization_id: organization.id,
  brand_id: brand.id,
  branch_id: branch.id,
  username: owner.username,
  password:
)}"
