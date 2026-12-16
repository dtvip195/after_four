module PermissionProfileAuthorityTestSupport
  REPORT_DIMENSIONS = {
    "pos.reporting.daily_close.read" => %w[sales daily],
    "pos.reporting.daily_close.prepare" => %w[sales daily],
    "pos.reporting.daily_close.finalize" => %w[sales daily],
    "pos.inventory.cost.read" => %w[inventory_cost custom]
  }.freeze

  def create_permission_profile_membership(user:, branch:)
    assignment_owner = permission_profile_assignment_owner
    profile = AccessControl::Infrastructure::Persistence::PermissionProfileRecord.create!(
      brand_id: branch.brand_id,
      name: "Request spec #{SecureRandom.hex(6)}",
      description: "Explicit request-spec capability grants",
      status: "active"
    )
    revision = AccessControl::Infrastructure::Persistence::PermissionProfileRevisionRecord.create!(
      permission_profile: profile,
      brand_id: branch.brand_id,
      version: 1,
      status: "published",
      created_by_owner_identity_id: assignment_owner.id,
      published_at: Time.current
    )
    AccessControl::Infrastructure::Persistence::WorkforceBranchMembershipRecord.create!(
      user:,
      brand_id: branch.brand_id,
      branch_id: branch.id,
      permission_profile_revision: revision,
      status: "active",
      assigned_at: Time.current,
      assigned_by_owner_identity_id: assignment_owner.id
    )
  end

  def grant_permission_profile_capability(membership:, capability:)
    revision = membership.permission_profile_revision
    AccessControl::Infrastructure::Persistence::PermissionGrantRecord.find_or_create_by!(
      permission_profile_revision: revision,
      capability_code: capability
    )
    category, period = REPORT_DIMENSIONS[capability]
    return unless category

    AccessControl::Infrastructure::Persistence::ReportPermissionGrantRecord.find_or_create_by!(
      permission_profile_revision: revision,
      report_category: category,
      period_scope: period,
      branch_scope: "current_branch"
    )
  end

  def select_permission_profile_branch(membership:, csrf_token:, cookie: nil)
    headers = {
      "Origin" => "http://localhost:5173",
      "X-CSRF-Token" => csrf_token
    }
    headers["Cookie"] = cookie if cookie
    patch "/api/v1/auth/session/branch",
      params: { membership_id: membership.id },
      headers:,
      as: :json
    expect(response).to have_http_status(:no_content), response.body
  end

  def select_permission_profile_branch_with_bearer(membership:, token:)
    patch "/api/v1/auth/session/branch",
      params: { membership_id: membership.id },
      headers: { "Authorization" => "Bearer #{token}" },
      as: :json
    expect(response).to have_http_status(:no_content), response.body
  end

  private

  def permission_profile_assignment_owner
    Identity::Infrastructure::Persistence::OwnerIdentityRecord.find_or_create_by!(
      owner_code: "permission-profile-request-spec-owner"
    ) do |record|
      record.display_name = "Permission Profile Request Spec Owner"
      record.status = "active"
    end
  end
end
