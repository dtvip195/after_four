require "rails_helper"

RSpec.describe Platform::AuditEvidence::Infrastructure::OwnedTransaction do
  self.use_transactional_tests = false

  subject(:wrapper) { described_class.new(record_class: record_class) }

  let(:record_class) { Platform::AuditEvidence::Infrastructure::Persistence::Record }

  it "issues a capability bound to the exact checked-out connection and outer transaction" do
    yielded_capability = nil

    result = wrapper.call do |capability, connection|
      yielded_capability = capability
      expect(capability.verify!(connection: connection, transaction: record_class.current_transaction)).to be(true)
      expect { capability.dup }.to raise_error(TypeError, /cannot be copied/)
      expect { capability.clone }.to raise_error(TypeError, /cannot be copied/)
      :completed
    end

    expect(result).to eq(:completed)
    expect do
      yielded_capability.verify!(connection: record_class.connection, transaction: record_class.current_transaction)
    end.to raise_error(Platform::AuditEvidence::Infrastructure::StaleTransactionCapability)
  end

  it "rejects a pre-existing ambient transaction" do
    record_class.transaction do
      expect { wrapper.call { raise "must not run" } }
        .to raise_error(Platform::AuditEvidence::Infrastructure::TransactionOwnershipMismatch)
    end
  end

  it "rejects a different transaction object even on the same connection" do
    wrapper.call do |capability, connection|
      expect do
        capability.verify!(connection: connection, transaction: ActiveRecord::Transaction::NULL_TRANSACTION)
      end.to raise_error(Platform::AuditEvidence::Infrastructure::TransactionScopeMismatch)
    end
  end

  it "distinguishes a capability presented on another connection" do
    wrapper.call do |capability, _connection, transaction|
      other_connection = double("connection", pool: Object.new, raw_connection: Object.new)

      expect do
        capability.verify!(connection: other_connection, transaction: transaction)
      end.to raise_error(Platform::AuditEvidence::Infrastructure::TransactionConnectionMismatch)
    end
  end
end
