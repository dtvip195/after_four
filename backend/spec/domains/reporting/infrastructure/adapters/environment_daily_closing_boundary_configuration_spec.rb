require "rails_helper"

RSpec.describe Reporting::Infrastructure::Adapters::EnvironmentDailyClosingBoundaryConfiguration do
  let(:branch_id) { "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa" }
  let(:other_branch_id) { "22222222-2222-4222-8222-222222222222" }
  let(:key) { described_class::ENVIRONMENT_KEY }

  it "uses the approved midnight boundary when no Branch override is supplied" do
    configuration = described_class.new(environment: {})

    expect(configuration.cutoff_minutes(branch_id: branch_id)).to eq(0)
  end

  it "returns the exact Branch-specific minute offset" do
    configuration = described_class.new(environment: {
      key => { branch_id => 240 }.to_json
    })

    expect(configuration.cutoff_minutes(branch_id: branch_id)).to eq(240)
    expect(configuration.cutoff_minutes(branch_id: other_branch_id)).to eq(0)
  end

  it "fails closed for malformed, ambiguous, or out-of-range configuration" do
    candidates = [
      { key => "{" },
      { key => { branch_id.upcase => 0 }.to_json },
      { key => { branch_id => -1 }.to_json },
      { key => { branch_id => 1440 }.to_json },
      { key => { "default" => 0 }.to_json }
    ]

    candidates.each do |environment|
      expect do
        described_class.new(environment: environment).cutoff_minutes(branch_id: branch_id)
      end.to raise_error(
        Reporting::Domain::Errors::RuleViolation,
        "Daily Closing boundary configuration is invalid"
      )
    end
  end
end
