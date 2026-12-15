module IdentityComposition
  Dependencies = Data.define(:credential_authenticator, :session_store)

  module_function

  def dependencies
    Dependencies.new(
      credential_authenticator: Identity::Infrastructure::Adapters::BrandCredentialAuthenticator.new,
      session_store: Identity::Infrastructure::Adapters::BrandSessionStore.new
    )
  end

  def sign_in_use_case
    current = dependencies
    Identity::Application::UseCases::SignIn.new(
      credential_authenticator: current.credential_authenticator
    )
  end

  def authenticate_session_use_case
    Identity::Application::UseCases::AuthenticateSession.new(session_store: dependencies.session_store)
  end

  def validate_session_use_case
    Identity::Application::UseCases::ValidateSession.new(session_store: dependencies.session_store)
  end

  def sign_out_use_case
    Identity::Application::UseCases::SignOut.new(session_store: dependencies.session_store)
  end

  def revoke_own_sessions_use_case
    Identity::Application::UseCases::RevokeOwnSessions.new(session_store: dependencies.session_store)
  end

  def authorization_use_case
    Identity::Application::UseCases::Authorize.new
  end

  def business_authorization_use_case(
    role_assignment_reader: Identity::Infrastructure::Adapters::ActiveRecordRoleAssignmentReader.new,
    user_employee_link_reader: Identity::Infrastructure::Adapters::ActiveRecordUserEmployeeLinkReader.new,
    session_mfa_assurance: Identity::Infrastructure::Adapters::ActiveRecordSessionMfaAssurance.new,
    business_action_assurance: Identity::Infrastructure::Adapters::ActiveRecordBusinessActionAssurance.new,
    clock: -> { Time.now.utc }
  )
    organization_query = Organization::Application::Queries::ResolveBranchAncestry.new(
      reader: Organization::Infrastructure::Persistence::ActiveRecordBranchAncestryReader.new
    )
    workforce_query = Workforce::Application::Queries::ResolveEffectiveEmployeeBranchAccess.new(
      reader: Workforce::Infrastructure::Persistence::ActiveRecordEmployeeBranchAssignmentReader.new
    )

    legacy = Identity::Application::UseCases::AuthorizeBusinessOperation.new(
      branch_scope: Identity::Infrastructure::Adapters::OrganizationBranchScopeAdapter.new(
        organization_query: organization_query
      ),
      role_assignment_reader: role_assignment_reader,
      user_employee_link_reader: user_employee_link_reader,
      employee_branch_scope: Identity::Infrastructure::Adapters::WorkforceEmployeeBranchScopeAdapter.new(
        workforce_query: workforce_query
      ),
      session_mfa_assurance: session_mfa_assurance,
      business_action_assurance: business_action_assurance,
      clock: clock
    )
    Identity::Application::UseCases::TransitionalBusinessAuthorization.new(
      brand_authorization: AccessControlComposition.business_authorization,
      legacy_authorization: legacy
    )
  end

  def organization_authorization_use_case(
    role_assignment_reader: Identity::Infrastructure::Adapters::ActiveRecordRoleAssignmentReader.new,
    session_mfa_assurance: Identity::Infrastructure::Adapters::ActiveRecordSessionMfaAssurance.new,
    clock: -> { Time.now.utc }
  )
    Identity::Application::UseCases::AuthorizeOrganizationOperation.new(
      role_assignment_reader: role_assignment_reader,
      session_mfa_assurance: session_mfa_assurance,
      clock: clock
    )
  end

  def read_own_session_use_case
    Identity::Application::UseCases::ReadOwnSession.new
  end

  def workforce_branch_context_use_case
    Identity::Application::UseCases::ManageWorkforceBranchContext.new(
      membership_reader:
        AccessControl::Infrastructure::Adapters::ActiveRecordWorkforceBranchMembershipReader.new,
      session_store: dependencies.session_store
    )
  end

  def effective_role_assignments_query
    Identity::Application::Queries::ListEffectiveRoleAssignments.new(
      reader: Identity::Infrastructure::Adapters::ActiveRecordEffectiveRoleAssignmentsReader.new
    )
  end
end
