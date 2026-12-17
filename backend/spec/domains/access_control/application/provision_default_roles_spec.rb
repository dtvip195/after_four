require "spec_helper"
require_relative "../../../../app/contexts/access_control/domain/role_catalogue"
require_relative "../../../../app/contexts/access_control/application/ports/default_role_repository"
require_relative "../../../../app/contexts/access_control/application/use_cases/provision_default_roles"

RSpec.describe AccessControl::Application::UseCases::ProvisionDefaultRoles do
  let(:brand_id) { "11111111-1111-4111-8111-111111111111" }
  let(:root_identity_id) { "22222222-2222-4222-8222-222222222222" }
  let(:repository) { instance_double(AccessControl::Application::Ports::DefaultRoleRepository) }
  subject(:use_case) { described_class.new(repository:) }

  it "provisions the canonical roles using Platform Root provenance" do
    roles = AccessControl::Domain::RoleCatalogue.default_roles
    allow(repository).to receive(:provision).and_return(roles)

    expect(use_case.call(
      brand_id:,
      created_by_platform_root_identity_id: root_identity_id
    )).to eq(roles)
    expect(repository).to have_received(:provision).with(
      brand_id:,
      created_by_platform_root_identity_id: root_identity_id,
      roles:
    )
  end

  it "rejects malformed tenant and creator references before persistence" do
    allow(repository).to receive(:provision)

    expect do
      use_case.call(brand_id: "not-a-brand", created_by_platform_root_identity_id: root_identity_id)
    end.to raise_error(ArgumentError, "invalid identifier")
    expect(repository).not_to have_received(:provision)
  end
end
