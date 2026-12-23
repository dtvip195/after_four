module OwnerBrandManagementComposition
  class Branches
    def initialize(use_case:)
      @use_case = use_case
    end

    def call(operation:, context:, **input)
      unless Identity::Application::Contracts::TrustedOwnerContext.trusted?(context) &&
        context.brand_id && context.owner_brand_assignment_id
        return BrandManagement::Application::Contracts::OwnerBrandManagementResult.failure(
          "authentication_required"
        )
      end

      scope = BrandManagement::Application::Contracts::TrustedOwnerScope.__send__(
        :issue,
        owner_identity_id: context.owner_identity_id,
        brand_id: context.brand_id
      )
      @use_case.call(operation:, context: scope, **input)
    end
  end

  module_function

  def branches
    Branches.new(use_case: BrandManagement::Application::UseCases::ManageOwnerBrand.new(
      repository: BrandManagement::Infrastructure::Persistence::ActiveRecordOwnerBrandDirectory.new,
      unit_of_work: BrandManagement::Infrastructure::Persistence::ActiveRecordUnitOfWork.new,
      onboarding_registrar: OwnerBranchOnboardingRegistrar.new,
      audit_log: PlatformAdministrationAuditLog.new
    ))
  end

  def workforce_accounts
    Identity::Application::UseCases::ManageOwnerWorkforceAccounts.new(
      repository:
        Identity::Infrastructure::Persistence::ActiveRecordOwnerWorkforceAccounts.new(
          audit_log: PlatformAdministrationAuditLog.new,
          brand_directory: IdentityAdministrationComposition.brand_directory
        )
    )
  end

  def employees
    Identity::Application::UseCases::ManageOwnerEmployees.new(
      repository: Identity::Infrastructure::Persistence::ActiveRecordOwnerEmployeeDirectory.new(
        audit_log: PlatformAdministrationAuditLog.new,
        branch_onboarding: BranchOnboardingComposition.use_case,
        brand_directory: IdentityAdministrationComposition.brand_directory,
        employee_record: Workforce::Infrastructure::Persistence::EmployeeRecord,
        user_employee_link_record: Identity::Infrastructure::Persistence::UserEmployeeLinkRecord,
        membership_record: AccessControl::Infrastructure::Persistence::WorkforceBranchMembershipRecord,
        branch_record: BrandManagement::Infrastructure::Persistence::BranchRecord,
        permission_profile_revision_record: AccessControl::Infrastructure::Persistence::PermissionProfileRevisionRecord
      )
    )
  end
end
