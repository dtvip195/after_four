require "rails_helper"

RSpec.describe Organization::Application::Queries::ReadOperationalContextDirectory do
  let(:contracts) { Organization::Application::Contracts }
  let(:reader_port) { Organization::Application::Ports::OperationalContextDirectoryReader }

  it "returns only a typed bounded Organization directory" do
    organization_id = SecureRandom.uuid
    branch = reader_port::BranchFact.new(id: SecureRandom.uuid, name: "First Branch", timezone_name: "Asia/Ho_Chi_Minh")
    brand = reader_port::BrandFact.new(id: SecureRandom.uuid, name: "AF", branches: [ branch ])
    reader = Class.new do
      define_method(:initialize) { |result| @result = result }
      define_method(:read) { |**| @result }
    end.new(reader_port::Result.found(organization_name: "After Four", brands: [ brand ]))

    result = described_class.new(reader:).call(
      organization_reference: contracts::OrganizationReference.new(organization_id)
    )

    expect(result).to be_found
    expect(result.directory).to have_attributes(id: organization_id, name: "After Four")
    expect(result.directory.brands.first.branches.first.name).to eq("First Branch")
  end
end
