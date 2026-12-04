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

  it "keeps Catalog composition out of Audit Evidence persistence records" do
    source = Rails.root.join("app/composition/catalog_commercial_composition.rb").read
    expect(source).not_to include("OrganizationEventRecord")
    expect(source).to include("Application::FindCatalogAppendReceipt")
  end
end
