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

  def business_authorization_use_case
    AccessControlComposition.business_authorization
  end

  def brand_authorization_use_case(
    authority: AccessControlComposition.branch_permission_authority,
    clock: -> { Time.now.utc }
  )
    Identity::Application::UseCases::AuthorizeBrandOperation.new(
      authority:,
      clock: clock
    )
  end

  def read_own_session_use_case
    Identity::Application::UseCases::ReadOwnSession.new
  end

  def workforce_branch_context_use_case
    Identity::Application::UseCases::ManageWorkforceBranchContext.new(
      membership_reader: AccessControlComposition.workforce_branch_membership_reader,
      session_store: dependencies.session_store
    )
  end

  def owner_branch_context_use_case
    Identity::Application::UseCases::ManageOwnerBranchContext.new(
      directory: OwnerBranchContextDirectoryAdapter.new,
      session_store:
        Identity::Infrastructure::Adapters::ActiveRecordOwnerSessionBranchContext.new
    )
  end
end
