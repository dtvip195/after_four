require "rails_helper"
require "open3"

RSpec.describe Payments::Domain::Policies::BankBeneficiaryConfigurationPolicy do
  it "validates the public QR checksum without depending on Rails" do
    error_path = Rails.root.join(
      "app/contexts/payments/domain/errors/rule_violation.rb"
    )
    policy_path = Rails.root.join(
      "app/contexts/payments/domain/policies/bank_beneficiary_configuration_policy.rb"
    )
    program = <<~RUBY
      require #{error_path.to_s.inspect}
      require #{policy_path.to_s.inspect}
      policy = Payments::Domain::Policies::BankBeneficiaryConfigurationPolicy.new
      prefix = "0002010102115802VN6304"
      payload = "\#{prefix}\#{format('%04X', policy.crc16(prefix))}"
      abort "QR validation failed" unless policy.validate_qr_payload!(payload) == payload
    RUBY

    _stdout, stderr, status = Open3.capture3(RbConfig.ruby, "-e", program)

    expect(status).to be_success, stderr
  end
end
