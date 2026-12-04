class OrderingTransactionAdapter
  include Orders::Application::Ports::UnitOfWork

  Context = Data.define(:capability, :connection, :transaction)

  def initialize(
    isolation: nil,
    transaction: Platform::AuditEvidence::Infrastructure::ParticipatingTransaction.new(isolation: isolation)
  )
    @transaction = transaction
  end

  def call
    transaction.call do |capability, connection, transaction_object|
      yield Context.new(capability: capability, connection: connection, transaction: transaction_object)
    end
  rescue Platform::AuditEvidence::Infrastructure::TransactionIsolationMismatch => error
    raise Orders::Application::Ports::UnitOfWork::IncompatibleIsolation, error.message
  rescue Platform::AuditEvidence::Infrastructure::TransactionIdentityMismatch => error
    raise Orders::Application::Ports::UnitOfWork::TransactionIntegrityFailure, error.message
  rescue ActiveRecord::SerializationFailure, ActiveRecord::Deadlocked => error
    raise Orders::Application::Ports::UnitOfWork::Conflict, error.message
  end

  private

  attr_reader :transaction
end
