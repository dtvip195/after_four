require "rails_helper"

RSpec.describe Platform::AuditEvidence::Application::FindAppendReceipt do
  let(:lookup) do
    Platform::AuditEvidence::Application::Contracts::AppendReceiptLookup.new(
      organization_id: SecureRandom.uuid,
      producer_key: "catalog.commercial_administration",
      stable_attempt_key: "catalog.price.create/example"
    )
  end

  it "queries through the Audit Application port" do
    receipt = Object.new
    reader = instance_double(
      Platform::AuditEvidence::Application::Ports::AppendReceiptReader,
      find: receipt
    )

    expect(described_class.new(reader:).call(lookup:)).to equal(receipt)
  end

  it "maps reader unavailability to the Audit Application error" do
    reader = instance_double(Platform::AuditEvidence::Application::Ports::AppendReceiptReader)
    allow(reader).to receive(:find)
      .and_raise(Platform::AuditEvidence::Application::Ports::AppendReceiptReader::Unavailable)

    expect { described_class.new(reader:).call(lookup:) }
      .to raise_error(Platform::AuditEvidence::Application::Errors::StorageUnavailable)
  end
end
