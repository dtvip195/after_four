require "rails_helper"

RSpec.describe "sensitive request parameter filtering" do
  it "redacts persisted bank-beneficiary secrets from Rails request logs" do
    filtered = ActiveSupport::ParameterFilter
      .new(Rails.application.config.filter_parameters)
      .filter(
        "account_holder" => "Disposable account holder",
        "account_number" => "0123456789",
        "qr_payload" => "0002010102126304ABCD",
        "bank_name" => "Disposable test bank"
      )

    expect(filtered).to include(
      "account_holder" => "[FILTERED]",
      "account_number" => "[FILTERED]",
      "qr_payload" => "[FILTERED]",
      "bank_name" => "Disposable test bank"
    )
  end
end
