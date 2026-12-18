require "rails_helper"

RSpec.describe "AccessControl context boundary" do
  let(:access_control_files) do
    Dir[Rails.root.join("app/contexts/access_control/**/*.rb")].sort
  end

  it "does not depend on Identity or BrandManagement Infrastructure" do
    forbidden = /\b(?:Identity|BrandManagement)::Infrastructure\b/

    access_control_files.each do |path|
      expect(File.read(path)).not_to match(forbidden), path
    end
  end

  it "does not restore cross-context Active Record associations" do
    forbidden = /class_name:\s*["'](?:Identity|BrandManagement)::Infrastructure::/

    access_control_files.each do |path|
      expect(File.read(path)).not_to match(forbidden), path
    end
  end

  it "keeps AccessControl Domain independent of every other Bounded Context Domain" do
    domain_files = Dir[Rails.root.join("app/contexts/access_control/domain/**/*.rb")].sort
    forbidden = /\b(?:Identity|BrandManagement|Orders|Payments|Preparation|Catalog)::Domain\b/

    domain_files.each do |path|
      expect(File.read(path)).not_to match(forbidden), path
    end
  end

  it "defines narrow owning-context Application ports for identity and Brand data" do
    identity_port = File.read(
      Rails.root.join("app/contexts/identity/application/ports/access_control_directory.rb")
    )
    brand_port = File.read(
      Rails.root.join("app/contexts/brand_management/application/ports/access_control_directory.rb")
    )
    composition = File.read(
      Rails.root.join("app/composition/access_control_context_directory_adapter.rb")
    )

    expect(identity_port).to include("module AccessControlDirectory")
    expect(brand_port).to include("module AccessControlDirectory")
    expect(composition).to include(
      "Identity::Application::Ports::AccessControlDirectory",
      "BrandManagement::Application::Ports::AccessControlDirectory"
    )
  end
end
