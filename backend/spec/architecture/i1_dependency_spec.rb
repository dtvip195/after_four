require "rails_helper"
require "yaml"

RSpec.describe "I1 layered dependency boundaries" do
  let(:backend_root) { Rails.root }

  it "keeps Brand Management, Identity, and Platform Application code outward-dependency-free" do
    application_files = Dir[
      backend_root.join("app/contexts/{brand_management,identity,platform}/**/application/**/*.rb")
    ]

    expect(application_files).not_to be_empty
    application_files.each do |path|
      expect(File.read(path)).not_to match(
        /\b(?:ActiveRecord|ApplicationRecord|Devise|Rails|PG::|ENV)\b|\b[A-Z][A-Za-z0-9]*Composition\b/
      ), path
    end
  end

  it "keeps every Domain layer independent of framework extensions" do
    domain_files = Dir[backend_root.join("app/contexts/*/domain/**/*.rb")]
    forbidden_dependency = /
      \b(?:ActiveSupport|ActiveRecord|ApplicationRecord|ActionController|Devise|Pundit|Rails)\b |
      \bPG:: |
      \.(?:seconds?|minutes?|hours?|days?|weeks?)\b
    /x

    expect(domain_files).not_to be_empty
    domain_files.each do |path|
      expect(File.read(path)).not_to match(forbidden_dependency), path
    end
  end

  it "has Infrastructure implement inward-owned ports" do
    expect(
      BrandManagement::Infrastructure::Persistence::ActiveRecordBrandAncestryReader.ancestors
    ).to include(BrandManagement::Application::Ports::BrandAncestryReader)
    expect(
      BrandManagement::Infrastructure::Persistence::ActiveRecordPlatformDirectoryRepository.ancestors
    ).to include(BrandManagement::Application::Ports::PlatformDirectoryRepository)
    expect(
      Identity::Infrastructure::Adapters::BrandScopeAdapter.ancestors
    ).to include(Identity::Application::Ports::BrandScope)
    expect(
      Identity::Infrastructure::Adapters::DeviseCredentialAuthenticator.ancestors
    ).to include(Identity::Application::Ports::CredentialAuthenticator)
    expect(
      Identity::Infrastructure::Persistence::ActiveRecordPrivilegedIdentityAdministration.ancestors
    ).to include(Identity::Application::Ports::PrivilegedIdentityAdministration)
    expect(
      Identity::Infrastructure::Persistence::ActiveRecordWorkforceIdentityAdministration.ancestors
    ).to include(Identity::Application::Ports::WorkforceIdentityAdministration)
    expect(
      AccessControl::Infrastructure::Adapters::ActiveRecordWorkforceMembershipAdministration.ancestors
    ).to include(Identity::Application::Ports::WorkforceMembershipAdministration)
  end

  it "keeps administration coordinators on context-owned Application contracts" do
    coordinator_paths = [
      backend_root.join("app/contexts/platform/administration/application/workflows/administration_workflow.rb"),
      backend_root.join("app/contexts/identity/application/workflows/owner_administration_workflow.rb"),
      *%w[
      delegated_workforce_invitation_provisioning.rb
      workforce_access_invitation_acceptance.rb
      workforce_account_recovery.rb
      owner_security_notification_relay.rb
      workforce_security_notification_relay.rb
      platform_root_security_notification_relay.rb
      ].map { |name| backend_root.join("app/composition", name) }
    ]

    coordinator_paths.each do |path|
      source = File.read(path)

      expect(source).not_to match(/::Infrastructure/), path.to_s
      expect(source).not_to match(
        /\b(?:Brand|Branch|OwnerIdentity|OwnerBrandAssignment|AccessInvitation|
          InvitationDelegation|EmployeeBranchAssignment|SupportAccessGrant|Event)Record\b/x
      ), path.to_s
    end
  end

  it "keeps Root WebAuthn isolated from password-based Owner authentication" do
    root_adapter = Identity::Infrastructure::Adapters::WebauthnPlatformRootAuthentication
    owner_adapter = Identity::Infrastructure::Adapters::PasswordOwnerAuthentication

    expect(root_adapter.ancestors).to include(Identity::Infrastructure::Security::SecretVerifier)
    expect(owner_adapter.ancestors).to include(Identity::Infrastructure::Security::SecretVerifier)
    expect(owner_adapter.name).not_to include("Webauthn")
    expect(owner_adapter.const_defined?(:CredentialRecord, false)).to be(false)
    expect(
      backend_root.join(
        "app/contexts/identity/infrastructure/adapters/webauthn_owner_authentication.rb"
      )
    ).not_to exist
  end

  it "prevents Brand Management and Identity from reading each other's persistence" do
    identity_adapter = File.read(
      backend_root.join("app/contexts/identity/infrastructure/adapters/brand_scope_adapter.rb")
    )
    brand_reader = File.read(
      backend_root.join(
        "app/contexts/brand_management/infrastructure/persistence/active_record_brand_ancestry_reader.rb"
      )
    )

    expect(identity_adapter).not_to match(/BrandManagement::Infrastructure|BrandRecord/)
    expect(brand_reader).not_to include("Identity::")
  end

  it "keeps Access Control membership persistence behind an Identity-owned port" do
    identity_persistence = Dir[
      backend_root.join("app/contexts/identity/infrastructure/persistence/**/*.rb")
    ]

    identity_persistence.each do |path|
      expect(File.read(path)).not_to include("AccessControl::Infrastructure"), path
    end

    expect(
      Identity::Infrastructure::Persistence::UserRecord.reflect_on_association(
        :workforce_branch_memberships
      )
    ).to be_nil
  end

  it "projects Reporting growth metrics through provider-owned Application queries" do
    projection_source = File.read(
      backend_root.join(
        "app/contexts/reporting/infrastructure/persistence/active_record_growth_overview_projection.rb"
      )
    )

    expect(projection_source).not_to match(/(?:Orders|Payments|Customers|Loyalty)::Infrastructure/)
    expect(
      Orders::Infrastructure::Persistence::ActiveRecordGrowthMetricsReadModel.ancestors
    ).to include(Orders::Application::Ports::GrowthMetricsReadModel)
    expect(
      Payments::Infrastructure::Persistence::ActiveRecordGrowthMetricsReadModel.ancestors
    ).to include(Payments::Application::Ports::GrowthMetricsReadModel)
    expect(
      Customers::Infrastructure::Persistence::ActiveRecordGrowthMetricsReadModel.ancestors
    ).to include(Customers::Application::Ports::GrowthMetricsReadModel)
    expect(
      Loyalty::Infrastructure::Persistence::ActiveRecordGrowthMetricsReadModel.ancestors
    ).to include(Loyalty::Application::Ports::GrowthMetricsReadModel)
  end

  it "keeps Workforce independent of Identity and Brand Management internals" do
    workforce_files = Dir[backend_root.join("app/contexts/workforce/**/*.rb")]

    workforce_files.each do |path|
      source = File.read(path)

      expect(source).not_to match(/\bIdentity::/), path
      expect(source).not_to match(/\bBrandManagement::(?!Application(?:::|\b))/), path
    end
  end

  it "keeps strict package boundaries explicit" do
    expect(YAML.safe_load_file(backend_root.join("app/contexts/brand_management/package.yml"))).to eq(
      "enforce_dependencies" => "strict",
      "dependencies" => [ "." ]
    )
    expect(YAML.safe_load_file(backend_root.join("app/contexts/identity/package.yml"))).to eq(
      "enforce_dependencies" => "strict",
      "dependencies" => [
        ".", "app/contexts/brand_management", "app/contexts/payments",
        "app/contexts/platform", "app/contexts/workforce"
      ]
    )
  end

  it "keeps Pundit at the HTTP policy boundary" do
    identity_domain_and_application = Dir[
      backend_root.join("app/contexts/identity/{domain,application}/**/*.rb")
    ]
    policy_files = Dir[backend_root.join("app/policies/**/*.rb")]

    expect(policy_files).not_to be_empty
    identity_domain_and_application.each do |path|
      expect(File.read(path)).not_to include("Pundit"), path
    end
    policy_files.each do |path|
      expect(File.read(path)).not_to match(/::Infrastructure|ApplicationRecord|ActiveRecord/), path
    end
  end
end
