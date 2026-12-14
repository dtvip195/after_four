require "rails_helper"
require "yaml"

RSpec.describe "I1 layered dependency boundaries" do
  let(:backend_root) { Rails.root }
  let(:workforce_non_application_reference) do
    /Workforce::(?!Application(?:::|\b))/
  end

  it "keeps Organization and Identity Application code framework-independent" do
    application_files = Dir[
      backend_root.join("app/contexts/{organization,identity}/application/**/*.rb")
    ]

    expect(application_files).not_to be_empty
    application_files.each do |path|
      source = File.read(path)

      expect(source).not_to match(/\b(?:ActiveRecord|ApplicationRecord|Devise|Rails|PG::)/), path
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

  it "has Infrastructure implement the inward-owned ports" do
    expect(
      Organization::Infrastructure::Persistence::ActiveRecordBrandAncestryReader.ancestors
    ).to include(Organization::Application::Ports::BrandAncestryReader)
    expect(
      Identity::Infrastructure::Adapters::OrganizationScopeAdapter.ancestors
    ).to include(Identity::Application::Ports::OrganizationScope)
    expect(
      Identity::Infrastructure::Adapters::DeviseCredentialAuthenticator.ancestors
    ).to include(Identity::Application::Ports::CredentialAuthenticator)
    expect(
      Identity::Infrastructure::Adapters::ActiveRecordSessionStore.ancestors
    ).to include(Identity::Application::Ports::SessionStore)
    expect(
      Organization::Infrastructure::Persistence::ActiveRecordPlatformDirectoryRepository.ancestors
    ).to include(Organization::Application::Ports::PlatformDirectoryRepository)
    expect(
      Identity::Infrastructure::Persistence::ActiveRecordOwnerGovernanceRepository.ancestors
    ).to include(Identity::Application::Ports::OwnerGovernanceRepository)
    expect(
      Identity::Infrastructure::Persistence::ActiveRecordPrivilegedIdentityAdministration.ancestors
    ).to include(Identity::Application::Ports::PrivilegedIdentityAdministration)
    expect(
      Identity::Infrastructure::Persistence::ActiveRecordWorkforceIdentityAdministration.ancestors
    ).to include(Identity::Application::Ports::WorkforceIdentityAdministration)
    expect(
      Workforce::Infrastructure::Persistence::ActiveRecordAccessAdministration.ancestors
    ).to include(Workforce::Application::Ports::AccessAdministration)
    expect(
      Platform::Administration::Infrastructure::Persistence::ActiveRecordSupportAccessStore.ancestors
    ).to include(Platform::Administration::Application::Ports::SupportAccessStore)
    expect(
      Platform::Administration::Infrastructure::Persistence::ActiveRecordAuditTrail.ancestors
    ).to include(Platform::Administration::Application::Ports::AuditTrail)
  end

  it "keeps Platform Administration coordinators on context-owned Application contracts" do
    coordinator_paths = %w[
      platform_administration_repository.rb
      brand_owner_administration_repository.rb
      owner_governance_lifecycle.rb
      delegated_workforce_invitation_provisioning.rb
      workforce_access_invitation_acceptance.rb
      workforce_account_recovery.rb
      owner_security_notification_relay.rb
      workforce_security_notification_relay.rb
      platform_root_security_notification_relay.rb
    ].map { |name| backend_root.join("app/composition", name) }

    coordinator_paths.each do |path|
      source = File.read(path)

      expect(source).not_to match(/::Infrastructure/), path.to_s
      expect(source).not_to match(
        /\b(?:
          Brand|Organization|Branch|OwnerIdentity|BrandOwnerMembership|
          OwnerMembershipProposal|OwnerMembershipDecision|AccessInvitation|
          InvitationDelegation|EmployeeBranchAssignment|SupportAccessGrant|Event
        )Record\b/x
      ), path.to_s
    end
  end

  it "keeps the Owner governance lifecycle framework-independent" do
    source = File.read(
      backend_root.join("app/contexts/identity/application/use_cases/owner_governance_lifecycle.rb")
    )

    expect(source).not_to match(/\b(?:ActiveRecord|ApplicationRecord|Rails|PG::)/)
    expect(source).not_to match(/::Infrastructure/)
  end

  it "keeps administration coordinators free of Active Record mechanisms" do
    %w[
      platform_administration_repository.rb
      brand_owner_administration_repository.rb
      delegated_workforce_invitation_provisioning.rb
      workforce_access_invitation_acceptance.rb
      workforce_account_recovery.rb
    ].each do |name|
      path = backend_root.join("app/composition", name)
      expect(File.read(path)).not_to match(/\b(?:ActiveRecord|ApplicationRecord|PG::)/), path.to_s
    end
  end

  it "shares only low-level secret verification across isolated Root and Owner WebAuthn adapters" do
    adapters = [
      Identity::Infrastructure::Adapters::WebauthnOwnerAuthentication,
      Identity::Infrastructure::Adapters::WebauthnPlatformRootAuthentication
    ]
    adapter_paths = %w[
      webauthn_owner_authentication.rb
      webauthn_platform_root_authentication.rb
    ].map do |name|
      backend_root.join("app/contexts/identity/infrastructure/adapters", name)
    end

    adapters.each do |adapter|
      expect(adapter.ancestors).to include(Identity::Infrastructure::Security::SecretVerifier)
    end
    adapter_paths.each do |path|
      expect(File.read(path)).not_to match(
        /^\s*def (?:split_cookie|secure_digest_match\?|digest)\b/
      ), path.to_s
    end
  end

  it "prevents cross-context persistence access" do
    identity_adapter = File.read(
      backend_root.join("app/contexts/identity/infrastructure/adapters/organization_scope_adapter.rb")
    )
    organization_reader = File.read(
      backend_root.join(
        "app/contexts/organization/infrastructure/persistence/active_record_brand_ancestry_reader.rb"
      )
    )

    expect(identity_adapter).not_to match(/Organization::Infrastructure|BrandRecord|OrganizationRecord/)
    expect(organization_reader).not_to include("Identity::")
  end

  it "projects Reporting growth metrics through provider-owned Application queries" do
    projection_path = backend_root.join(
      "app/contexts/reporting/infrastructure/persistence/active_record_growth_overview_projection.rb"
    )
    projection_source = File.read(projection_path)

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

  it "keeps Identity behind future Workforce Application contracts" do
    identity_files = Dir[backend_root.join("app/contexts/identity/**/*.rb")]
    organization_files = Dir[backend_root.join("app/contexts/organization/**/*.rb")]

    identity_files.each do |path|
      expect(File.read(path)).not_to match(workforce_non_application_reference), path
    end
    organization_files.each do |path|
      expect(File.read(path)).not_to match(/\b(?:Identity|Workforce)::/), path
    end
  end

  it "keeps Workforce Domain and Application framework-independent" do
    workforce_domain_and_application = Dir[
      backend_root.join("app/contexts/workforce/{domain,application}/**/*.rb")
    ]

    expect(workforce_domain_and_application).not_to be_empty
    workforce_domain_and_application.each do |path|
      source = File.read(path)

      expect(source).not_to match(/\b(?:ActiveRecord|ApplicationRecord|Devise|Pundit|Rails|PG::)/), path
    end
  end

  it "keeps Workforce independent of Identity and Organization internals" do
    workforce_files = Dir[backend_root.join("app/contexts/workforce/**/*.rb")]

    workforce_files.each do |path|
      source = File.read(path)

      expect(source).not_to match(/\bIdentity::/), path
      expect(source).not_to match(/\bOrganization::(?!Application(?:::|\b))/), path
    end

    employee_record = File.read(
      backend_root.join("app/contexts/workforce/infrastructure/persistence/employee_record.rb")
    )
    expect(employee_record).not_to match(/\bbelongs_to\b|Organization::/)
  end

  it "keeps the schema-only Workforce package strict and root-only" do
    package = YAML.safe_load_file(backend_root.join("app/contexts/workforce/package.yml"))

    expect(package).to eq(
      "enforce_dependencies" => "strict",
      "dependencies" => [ "." ]
    )
  end

  it "adds no generic Workforce Membership and limits Employee write wiring to audited compositions" do
    workforce_files = Dir[backend_root.join("app/contexts/workforce/**/*")].select { |path| File.file?(path) }
    migration_files = Dir[backend_root.join("db/migrate/*.rb")]
    composition_files = Dir[backend_root.join("app/composition/**/*.rb")]
    audited_compositions = [
      backend_root.join("app/composition/create_audited_employee.rb").to_s,
      backend_root.join("app/composition/workforce_access_invitation_acceptance.rb").to_s
    ]

    workforce_files.each do |path|
      expect(File.read(path)).not_to match(/\b(?:Workforce)?Membership\b/), path
    end
    migration_files.each do |path|
      expect(File.read(path)).not_to match(/create_table\s+:memberships\b/), path
    end
    (composition_files - audited_compositions).each do |path|
      expect(File.read(path)).not_to match(/Workforce::.*(?:EmployeeRepository|EmployeeRecord)/), path
    end
    source = File.read(audited_compositions.first)
    expect(source).to include("Platform::AuditEvidence::Infrastructure::OwnedTransaction")
    expect(source).to include("Workforce::Application::UseCases::CreateEmployee")
    expect(source).not_to include("EmployeeRecord")
  end

  it "detects representative future Workforce persistence bypasses" do
    fixtures = [
      "Workforce::Infrastructure::Persistence::EmployeeRecord.find(employee_id)",
      "WorkforceAssignment = Workforce::Persistence::EmployeeBranchAssignmentRecord",
      "Workforce::Domain::EmployeeBranchAssignment.new"
    ]

    fixtures.each do |source|
      expect(source).to match(workforce_non_application_reference)
    end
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
      source = File.read(path)

      expect(source).not_to match(/::Infrastructure|ApplicationRecord|ActiveRecord/), path
    end
  end
end
