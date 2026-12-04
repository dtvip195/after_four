require "rails_helper"

RSpec.describe OrderingTransactionAdapter do
  it "maps only a true PostgreSQL isolation mismatch to IncompatibleIsolation" do
    transaction = double("transaction")
    allow(transaction).to receive(:call)
      .and_raise(Platform::AuditEvidence::Infrastructure::TransactionIsolationMismatch)

    expect { described_class.new(transaction: transaction).call { raise "must not yield" } }
      .to raise_error(Orders::Application::Ports::UnitOfWork::IncompatibleIsolation)
  end

  [
    Platform::AuditEvidence::Infrastructure::TransactionConnectionMismatch,
    Platform::AuditEvidence::Infrastructure::TransactionOwnershipMismatch,
    Platform::AuditEvidence::Infrastructure::TransactionScopeMismatch,
    Platform::AuditEvidence::Infrastructure::TransactionThreadMismatch,
    Platform::AuditEvidence::Infrastructure::TransactionFiberMismatch,
    Platform::AuditEvidence::Infrastructure::StaleTransactionCapability
  ].each do |failure|
    it "preserves #{failure.name.demodulize} as a transaction integrity failure" do
      transaction = double("transaction")
      allow(transaction).to receive(:call).and_raise(failure)

      expect { described_class.new(transaction: transaction).call { raise "must not yield" } }
        .to raise_error(Orders::Application::Ports::UnitOfWork::TransactionIntegrityFailure)
    end
  end
end
