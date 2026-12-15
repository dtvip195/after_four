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

  it "redacts every Platform Root PIN field from Rails request logs" do
    filtered = ActiveSupport::ParameterFilter
      .new(Rails.application.config.filter_parameters)
      .filter(
        "pin" => "86420975",
        "pin_confirmation" => "86420975",
        "new_pin" => "97531086",
        "new_pin_confirmation" => "97531086",
        "account_identifier" => "after-four-root"
      )

    expect(filtered).to include(
      "pin" => "[FILTERED]",
      "pin_confirmation" => "[FILTERED]",
      "new_pin" => "[FILTERED]",
      "new_pin_confirmation" => "[FILTERED]",
      "account_identifier" => "after-four-root"
    )
  end
end
