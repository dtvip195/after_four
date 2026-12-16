require "rails_helper"
require "open3"
require "tmpdir"

RSpec.describe "SQL structure security supplement" do
  it "is owned by Audit Evidence Infrastructure" do
    expect(
      Platform::AuditEvidence::Infrastructure::StructureSqlSecuritySupplement
    ).to respond_to(:apply!)
  end

  it "keeps the disposable structure generator coupled to the mandatory supplement" do
    generator = Rails.root.join("script/dump_disposable_structure").read

    expect(generator).to include(
      'require_relative "../app/contexts/platform/audit_evidence/infrastructure/structure_sql_security_supplement"',
      "Platform::AuditEvidence::Infrastructure::StructureSqlSecuritySupplement.apply!(target)"
    )
  end

  it "does not require the restricted migration executor to own the public schema" do
    structure = Rails.root.join("db/structure.sql").read

    expect(structure).not_to match(/^COMMENT ON SCHEMA public IS /)
  end

  it "restores the canonical Owner governance policy history" do
    policies = ActiveRecord::Base.connection.select_all(<<~SQL).to_a
      SELECT version, status, retired_at IS NOT NULL AS retired
      FROM public.owner_governance_policies
      ORDER BY version
    SQL

    expect(policies).to eq(
      [
        { "version" => "provisional-v1", "status" => "retired", "retired" => true },
        { "version" => "qualified-majority-v2", "status" => "approved", "retired" => false }
      ]
    )
    expect(ActiveRecord::Base.connection.select_value(<<~SQL)).to be(true)
      SELECT retired.retired_at = active.effective_from
      FROM public.owner_governance_policies AS retired
      CROSS JOIN public.owner_governance_policies AS active
      WHERE retired.version = 'provisional-v1'
        AND active.version = 'qualified-majority-v2'
    SQL
  end

  it "regenerates immutable catalog data and the legacy function ACL after schema dump" do
    Dir.mktmpdir("after-four-structure-dump") do |directory|
      structure_path = File.join(directory, "structure.sql")
      _output, error, status = Open3.capture3(
        { "RAILS_ENV" => "test", "SCHEMA" => structure_path },
        Rails.root.join("bin/rails").to_s,
        "db:schema:dump",
        chdir: Rails.root.to_s
      )

      expect(status).to be_success, error
      structure = File.read(structure_path)
      expect(structure.scan("REVOKE ALL ON FUNCTION public.prevent_audit_event_mutation() FROM PUBLIC;").length)
        .to eq(1)
      expect(structure.scan("'a4000000-0000-4000-8000-000000000001'::uuid").length).to eq(1)
      expect(structure).to include("'workforce.employee.created'")
      expect(structure.scan("'b4000000-0000-4000-8000-000000000101'::uuid").length).to eq(1)
      expect(structure).to include("'mutation_attempt_id'", "catalog.category.changed', 2")
      expect(structure.scan(/^  'c5000000-0000-4000-8000-00000000020[1-4]'::uuid/).length).to eq(4)
      expect(structure).to include(
        "'preparation.ticket.created'",
        "'preparation.item.started'",
        "'preparation.item.completed'",
        "'preparation.ticket.completed'"
      )
    end
  end

  it "leaves historical dumps unchanged before the activation migration" do
    structure = <<~SQL
      --
      -- PostgreSQL database dump complete
      --
    SQL

    with_structure(structure) do |path|
      described_supplement.apply!(path)

      expect(File.read(path)).to eq(structure)
    end
  end

  it "rejects an activated dump that is missing required Audit objects" do
    structure = <<~SQL
      ('20261201110000')
      --
      -- PostgreSQL database dump complete
      --
    SQL

    with_structure(structure) do |path|
      expect { described_supplement.apply!(path) }
        .to raise_error(RuntimeError, /missing required object/)
    end
  end

  it "rejects duplicate security supplement insertion" do
    structure = <<~SQL
      CREATE FUNCTION public.prevent_audit_event_mutation() RETURNS trigger
      CREATE TABLE public.brand_audit_event_catalog (
      ('20261201110000')
      #{described_supplement::SUPPLEMENT_MARKER}
      --
      -- PostgreSQL database dump complete
      --
    SQL

    with_structure(structure) do |path|
      expect { described_supplement.apply!(path) }
        .to raise_error(RuntimeError, /already contains the security supplement/)
    end
  end

  def described_supplement
    Platform::AuditEvidence::Infrastructure::StructureSqlSecuritySupplement
  end

  def with_structure(content)
    Dir.mktmpdir("after-four-structure-supplement") do |directory|
      path = File.join(directory, "structure.sql")
      File.write(path, content)
      yield path
    end
  end
end
