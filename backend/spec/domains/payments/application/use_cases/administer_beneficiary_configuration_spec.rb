require "rails_helper"

RSpec.describe Payments::Application::UseCases::AdministerBeneficiaryConfiguration do
  let(:security) do
    Payments::Infrastructure::Adapters::BankTransferBeneficiarySecurity.new(
      encoded_key: Base64.strict_encode64("b" * 32)
    )
  end
  let(:clock_time) { Time.utc(2026, 12, 13, 3, 0, 0) }
  let(:administration) do
    described_class.new(
      repository:
        Payments::Infrastructure::Adapters::ActiveRecordBeneficiaryConfigurationRepository.new,
      protection: security,
      unit_of_work: Payments::Infrastructure::Persistence::ActiveRecordUnitOfWork.new,
      clock: -> { clock_time }
    )
  end
  let(:brand) { create(:brand_record) }
  let(:branch) { create(:branch_record, brand:) }
  let(:owner) do
    Identity::Infrastructure::Persistence::OwnerIdentityRecord.create!(
      email: "bank-config-owner@example.test",
      display_name: "Bank Config Owner",
      status: "active",
      activated_at: clock_time
    )
  end
  let(:assignment) do
    Identity::Infrastructure::Persistence::OwnerBrandAssignmentRecord.create!(
      brand_id: brand.id,
      owner_identity_id: owner.id,
      status: "active",
      assigned_at: clock_time,
      assigned_by_type: "system_migration",
      assigned_by_id: SecureRandom.uuid
    )
  end

  it "orchestrates immutable versioning, protection, selection, and revocation" do
    first = configure(account_number: "000011112222")
    second = configure(account_number: "999988887777")
    records = Payments::Infrastructure::Persistence::BankTransferBeneficiaryConfigurationRecord
      .where(branch_id: branch.id).order(:version)

    expect(first).to have_attributes(version: 1, masked_account_number: "••••2222", status: "active")
    expect(second).to have_attributes(
      version: 2,
      masked_account_number: "••••7777",
      status: "active",
      supersedes_configuration_id: first.id
    )
    expect(records.first).to have_attributes(status: "revoked", revoked_at: clock_time)
    expect(records.last.account_number_ciphertext).not_to include("999988887777")

    reader = Payments::Infrastructure::Adapters::ActiveRecordBankTransferBeneficiaryConfiguration.new(
      security:,
      clock: -> { clock_time }
    )
    branch_reference = Payments::Application::Contracts::BranchReference.new(branch.id)
    configured = reader.fetch(branch_reference:)
    expect(configured).to be_configured
    expect(configured.configuration).to have_attributes(
      account_number: "999988887777",
      configuration_version: 2
    )

    administration.revoke(id: second.id, brand_id: brand.id, owner_assignment_id: assignment.id)
    expect(reader.fetch(branch_reference:)).to be_unconfigured
    expect { records.first.update!(bank_name: "Rewritten Bank") }
      .to raise_error(ActiveRecord::StatementInvalid, /invalid bank beneficiary configuration transition/)
    expect { records.first.destroy! }
      .to raise_error(ActiveRecord::StatementInvalid, /bank beneficiary configuration history is immutable/)
  end

  it "translates Domain and protection failures to the Application contract" do
    expect do
      administration.configure(
        brand_id: brand.id,
        branch_id: branch.id,
        owner_assignment_id: assignment.id,
        bank_name: " Disposable Test Bank",
        account_holder: "DISPOSABLE BENEFICIARY",
        account_number: "000011112222"
      )
    end.to raise_error(
      Payments::Application::Ports::BeneficiaryConfigurationAdministration::InvalidConfiguration
    )

    expect do
      administration.configure(
        brand_id: brand.id,
        branch_id: branch.id,
        owner_assignment_id: assignment.id,
        bank_name: "Disposable Test Bank",
        account_holder: "DISPOSABLE BENEFICIARY",
        account_number: "000011112222",
        qr_payload: "not-emvco"
      )
    end.to raise_error(
      Payments::Application::Ports::BeneficiaryConfigurationAdministration::InvalidConfiguration
    )
  end

  private

  def configure(account_number:)
    administration.configure(
      brand_id: brand.id,
      branch_id: branch.id,
      owner_assignment_id: assignment.id,
      bank_name: "Disposable Test Bank",
      account_holder: "DISPOSABLE BENEFICIARY",
      account_number:
    )
  end
end
