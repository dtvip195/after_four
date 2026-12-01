require "rails_helper"
require "open3"
require "tmpdir"

RSpec.describe "SQL structure security supplement" do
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
    end
  end
end
