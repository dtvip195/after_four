class PreparationExecutionTransactionAdapter
  include Preparation::Application::Ports::UnitOfWork

  Context = Data.define(:capability, :connection, :transaction)

  def initialize(
    transaction: Platform::AuditEvidence::Infrastructure::ParticipatingTransaction.new
  )
    @transaction = transaction
  end

  def call
    transaction.call do |capability, connection, transaction_object|
      yield Context.new(capability: capability, connection: connection, transaction: transaction_object)
    end
  rescue Platform::AuditEvidence::Infrastructure::TransactionIdentityMismatch => error
    raise Preparation::Application::Ports::UnitOfWork::IntegrityFailure, error.message
  rescue ActiveRecord::SerializationFailure, ActiveRecord::Deadlocked => error
    raise Preparation::Application::Ports::UnitOfWork::Conflict, error.message
  rescue ActiveRecord::ConnectionTimeoutError,
    ActiveRecord::ConnectionFailed,
    ActiveRecord::AdapterTimeout,
    ActiveRecord::StatementTimeout => error
    raise Preparation::Application::Ports::UnitOfWork::IntegrityFailure, error.message
  end

  private

  attr_reader :transaction
end
