require "rails_helper"

RSpec.describe Payments::Infrastructure::Adapters::EnvironmentBankTransferBeneficiaryConfiguration do
  let(:branch_id) { "11111111-1111-4111-8111-111111111111" }
  let(:branch_reference) { Payments::Application::Contracts::BranchReference.new(branch_id) }
  let(:key) { described_class::ENVIRONMENT_KEY }

  it "returns unconfigured when the authorized Branch has no supplied beneficiary" do
    result = described_class.new(environment: {}).fetch(branch_reference: branch_reference)

    expect(result).to be_unconfigured
  end

  it "returns a validated configuration" do
    environment = {
      key => {
        branch_id => {
          bank_name: "Test Bank",
          account_holder: "TEST BENEFICIARY",
          account_number: "000011112222"
        }
      }.to_json
    }

    result = described_class.new(environment: environment).fetch(branch_reference: branch_reference)

    expect(result).to be_configured
    expect(result.configuration).to have_attributes(
      bank_name: "Test Bank",
      account_holder: "TEST BENEFICIARY",
      account_number: "000011112222",
      configuration_version: 1,
      configuration_digest: match(/\A[0-9a-f]{64}\z/)
    )
  end

  it "fails closed for malformed JSON, unknown fields, or control characters" do
    malformed = described_class.new(environment: { key => "{" })
    unknown_field = described_class.new(environment: {
      key => { branch_id => {
        bank_name: "Test Bank", account_holder: "TEST BENEFICIARY",
        account_number: "000011112222", secret: "must-not-be-accepted"
      } }.to_json
    })
    control_character = described_class.new(environment: {
      key => { branch_id => {
        bank_name: "Test\nBank", account_holder: "TEST BENEFICIARY",
        account_number: "000011112222"
      } }.to_json
    })

    expect(malformed.fetch(branch_reference: branch_reference)).to be_invalid
    expect(unknown_field.fetch(branch_reference: branch_reference)).to be_invalid
    expect(control_character.fetch(branch_reference: branch_reference)).to be_invalid
  end
end
