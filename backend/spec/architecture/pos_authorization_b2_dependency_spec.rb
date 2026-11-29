require "spec_helper"
require "pathname"

RSpec.describe "POS-2A B2 dependency and non-activation boundary" do
  let(:backend_root) { Pathname.new(__dir__).join("../..").expand_path }
  let(:manifest_paths) do
    %w[
      app/contexts/workforce/domain/aggregates/employee_branch_assignment.rb
      app/contexts/workforce/domain/value_objects/employee_branch_assignment_id.rb
      app/contexts/workforce/domain/value_objects/branch_reference.rb
      app/contexts/workforce/domain/value_objects/brand_reference.rb
      app/contexts/workforce/domain/value_objects/owner_approval_reference.rb
      app/contexts/workforce/domain/value_objects/approving_actor_reference.rb
      app/contexts/workforce/application/contracts/effective_employee_branch_access.rb
      app/contexts/workforce/application/contracts/resolve_effective_employee_branch_access_result.rb
      app/contexts/workforce/application/ports/employee_branch_assignment_reader.rb
      app/contexts/workforce/application/queries/resolve_effective_employee_branch_access.rb
      app/contexts/workforce/infrastructure/persistence/employee_branch_assignment_record.rb
      app/contexts/workforce/infrastructure/persistence/employee_branch_assignment_mapper.rb
      app/contexts/workforce/infrastructure/persistence/active_record_employee_branch_assignment_reader.rb
      db/migrate/20261128120000_enable_btree_gist_for_workforce_assignments.rb
      db/migrate/20261128121000_create_employee_branch_assignments.rb
      spec/domains/workforce/domain/employee_branch_assignment_spec.rb
      spec/domains/workforce/application/queries/resolve_effective_employee_branch_access_spec.rb
      spec/domains/workforce/infrastructure/persistence/employee_branch_assignment_persistence_spec.rb
      spec/domains/workforce/infrastructure/persistence/employee_branch_assignment_concurrency_spec.rb
      spec/integration/pos_authorization_schema_spec.rb
      spec/integration/pos_authorization_migration_lifecycle_spec.rb
      spec/integration/pos_authorization_schema_equivalence_spec.rb
      spec/architecture/pos_authorization_b2_dependency_spec.rb
      db/structure.sql
      spec/support/disposable_migration_database.rb
    ]
  end

  it "keeps the exact approved 25-entry manifest present and unique" do
    expect(manifest_paths.length).to eq(25)
    expect(manifest_paths.uniq.length).to eq(25)
    expect(manifest_paths).to all(satisfy { |path| backend_root.join(path).file? })
  end

  it "keeps Workforce Domain and Application free of Rails and foreign Infrastructure" do
    manifest_paths.grep(%r{\Aapp/contexts/workforce/(domain|application)/}).each do |relative_path|
      source = File.read(backend_root.join(relative_path))
      expect(source).not_to match(/\b(?:ActiveRecord|ActionController|Pundit|Rails|Infrastructure)::?\b/), relative_path
      expect(source).not_to match(/\b(?:Identity|Organization|Audit)::/), relative_path
    end
  end

  it "has no B2 production writer or mutation API" do
    source = manifest_paths.first(13).map { |path| File.read(backend_root.join(path)) }.join("\n")
    expect(source).not_to match(/\b(?:create|terminate|correct|supersede|replace)_assignment\b/)
    expect(source).not_to include("save!")
    expect(source).not_to include("update!")
    expect(source).not_to include("destroy!")
  end

  it "limits B2 consumption to the authorized Identity Application-contract adapter and composition" do
    production_files = Dir[backend_root.join("{app,config,lib}/**/*.{rb,yml}")].sort
    forbidden = /EmployeeBranchAssignmentReader|ResolveEffectiveEmployeeBranchAccess|ActiveRecordEmployeeBranchAssignmentReader/
    allowed = manifest_paths.first(13).map { |path| backend_root.join(path).to_s }

    allowed += [
      backend_root.join("app/contexts/identity/infrastructure/adapters/workforce_employee_branch_scope_adapter.rb").to_s,
      backend_root.join("app/composition/identity_composition.rb").to_s
    ]

    references = production_files.reject { |path| allowed.include?(path) }.select do |path|
      File.read(path).match?(forbidden)
    end
    expect(references).to be_empty

    adapter = File.read(backend_root.join(
      "app/contexts/identity/infrastructure/adapters/workforce_employee_branch_scope_adapter.rb"
    ))
    expect(adapter).to include("Workforce::Application::Contracts")
    expect(adapter).not_to match(/EmployeeBranchAssignmentRecord|ActiveRecord::Base/)
  end

  it "does not add routes, policies, jobs, callbacks, initializers, seeds or feature flags" do
    guarded = Dir[backend_root.join("{app/controllers,app/policies,app/jobs,config/initializers}/**/*.rb")]
    guarded += [ backend_root.join("config/routes.rb").to_s, backend_root.join("db/seeds.rb").to_s ]
    guarded.select! { |path| File.file?(path) }
    forbidden = /EmployeeBranchAssignment|ResolveEffectiveEmployeeBranchAccess/

    guarded.each { |path| expect(File.read(path)).not_to match(forbidden), path }
  end

  it "does not treat opaque D6 UUIDs as approval or actor authority" do
    source = File.read(backend_root.join(
      "app/contexts/workforce/domain/aggregates/employee_branch_assignment.rb"
    ))
    expect(source).not_to match(/Audit|Identity|UserRecord|approved\?|authorized\?/)
  end

  it "excludes unauthorized B2 database proof before the example lifecycle begins" do
    database_specs = manifest_paths.grep(%r{\Aspec/(?:domains/workforce/infrastructure|integration/pos_authorization)})
    database_specs.each do |relative_path|
      expect(File.read(backend_root.join(relative_path))).not_to include("skip(")
    end

    rails_helper = File.read(backend_root.join("spec/rails_helper.rb"))
    expect(rails_helper).to include("filter_run_excluding b2_database: true")
  end
end
