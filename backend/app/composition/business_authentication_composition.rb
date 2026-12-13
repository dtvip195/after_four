module BusinessAuthenticationComposition
  module_function

  def service
    if Rails.env.production?
      unless ENV.fetch("AFTER_FOUR_DATABASE_MODE", "runtime") == "authentication"
        raise Identity::Infrastructure::Adapters::PostgresqlAuthenticationAuthority::Unavailable,
          "Business WebAuthn is available only in the isolated authentication process"
      end

      return Identity::Infrastructure::Adapters::PostgresqlWebauthnBusinessAuthentication.new
    end

    Identity::Infrastructure::Adapters::WebauthnBusinessAuthentication.new(
      branch_eligibility: BusinessAuthenticationBranchEligibilityAdapter.new
    )
  end
end
