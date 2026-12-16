require "rails_helper"

RSpec.describe "Brand-rooted repository architecture" do
  let(:repository_root) { Rails.root.parent }

  it "has no active Organization context, route, namespace, or persistence authority" do
    expect(Rails.root.join("app/contexts/organization")).not_to exist

    active_sources = [
      *Dir[Rails.root.join("app/**/*.rb")],
      Rails.root.join("config/routes.rb"),
      *Dir[repository_root.join("frontend/src/**/*.{ts,tsx}")],
      *Dir[repository_root.join("apps/mobile/src/**/*.{ts,tsx}")]
    ].select { |path| File.file?(path) }

    active_sources.each do |path|
      source = File.read(path)

      expect(source).not_to match(/\bOrganization(?:::|\b)/), path.to_s
      expect(source).not_to match(/\borganization_id\b/), path.to_s
      expect(source).not_to match(%r{/organization(?:s|/)}), path.to_s
    end

    structure = File.read(Rails.root.join("db/structure.sql"))
    expect(structure).not_to match(/\borganization_id\b/)
    expect(structure).not_to match(/\borganizations\b/)
    expect(structure).not_to match(/\borganization_audit_/)
  end

  it "uses one Owner-to-Brand relationship and one workforce Branch authority" do
    active_sources = Dir[Rails.root.join("app/**/*.rb")]
    active_sources.each do |path|
      source = File.read(path)

      expect(source).not_to match(/\bBrandOwnerMembership(?:Record)?\b/), path.to_s
      expect(source).not_to match(/\bbrand_owner_memberships\b/), path.to_s
    end

    structure = File.read(Rails.root.join("db/structure.sql"))
    expect(structure).to include("CREATE TABLE public.owner_brand_assignments")
    expect(structure).to include("CREATE TABLE public.workforce_branch_memberships")
    expect(structure).not_to include("CREATE TABLE public.brand_owner_memberships")
  end
end
