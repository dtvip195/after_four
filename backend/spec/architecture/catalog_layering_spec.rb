require "rails_helper"

RSpec.describe "Catalog Layered DDD boundaries" do
  it "keeps Catalog Domain source independent of Rails and Active Support" do
    files = Rails.root.glob("app/contexts/catalog/domain/**/*.rb")
    expect(files).not_to be_empty

    violations = files.filter_map do |file|
      source = file.read
      next unless source.match?(/\b(?:Rails|ActiveRecord|ActiveSupport)\b|\.(?:present\?|blank\?)/)

      file.relative_path_from(Rails.root).to_s
    end
    expect(violations).to be_empty
  end

  it "keeps Catalog composition limited to cross-context wiring" do
    source = Rails.root.join("app/composition/catalog_commercial_composition.rb").read
    expect(source).not_to include("OrganizationEventRecord")
    expect(source).not_to include("transaction.call do")
    expect(source).not_to include("mutation_boundary.open")
    expect(source).not_to include("case operation")
    expect(source).not_to include("Application::Append.new")
    expect(source).not_to include("Application::FindCatalogAppendReceipt")
    expect(source).to include("UseCases::ExecuteCommercialMutation.new")
  end

  it "places the commercial transaction and Audit workflow in Catalog Application" do
    source = Rails.root.join(
      "app/contexts/catalog/application/use_cases/execute_commercial_mutation.rb"
    ).read
    expect(source).to include("unit_of_work.call do")
    expect(source).to include("mutation_boundary.open")
    expect(source).to include("audit_gateway.append")
    expect(source).to include("audit_gateway.find_receipt")
    expect(source).to include("mutation_boundary.complete")
    expect(source).not_to match(/Infrastructure::|ActiveRecord|PG::/)

    ports = %w[
      commercial_mutation_unit_of_work runtime_mutation_boundary commercial_audit_gateway
    ]
    ports.each do |port|
      expect(Rails.root.join("app/contexts/catalog/application/ports/#{port}.rb")).to exist
    end
  end

  it "keeps Price and Branch Menu lifecycle and completeness policy out of Infrastructure" do
    source = Rails.root.join(
      "app/contexts/catalog/infrastructure/persistence/active_record_catalog_administration.rb"
    ).read

    expect(source).not_to include('record.lifecycle_status == "draft"')
    expect(source).not_to include("variant_commercially_complete?")
    expect(source).not_to include("applicable_groups_valid?")
    expect(source).not_to include("mark_menu_draft")
    expect(source).not_to match(/publication_status:\s*["']draft["']/)
  end

  it "keeps Catalog Application independent of Infrastructure concrete classes" do
    violations = Rails.root.glob("app/contexts/catalog/application/**/*.rb").filter_map do |file|
      file.relative_path_from(Rails.root).to_s if file.read.match?(/Catalog::Infrastructure|Infrastructure::/)
    end

    expect(violations).to be_empty
  end

  it "prevents Catalog from reaching across contexts through persistence records" do
    violations = Rails.root.glob("app/contexts/catalog/**/*.rb").filter_map do |file|
      foreign_contexts = file.read.scan(/\b([A-Z][A-Za-z0-9]*)::Infrastructure::Persistence/)
        .flatten.uniq - [ "Catalog" ]
      [ file.relative_path_from(Rails.root).to_s, foreign_contexts ] if foreign_contexts.any?
    end

    expect(violations).to be_empty
  end

  it "keeps Catalog controllers free of lifecycle and commercial-completeness policy" do
    violations = Rails.root.glob("app/controllers/**/*catalog*.rb").filter_map do |file|
      source = file.read
      next unless source.match?(/lifecycle_status\s*(?:==|!=|in\?)|commercially_complete|effective_published_price/)

      file.relative_path_from(Rails.root).to_s
    end

    expect(violations).to be_empty
  end
end
