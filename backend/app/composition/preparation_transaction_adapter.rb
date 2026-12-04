class PreparationTransactionAdapter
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
    raise Preparation::Application::Errors::DispatchIntakeFailure.new(
      "transaction_integrity_failure",
      classification: :evidence_integrity
    ), cause: error
  rescue ActiveRecord::SerializationFailure, ActiveRecord::Deadlocked => error
    raise Preparation::Application::Errors::DispatchIntakeFailure.new(
      "transaction_conflict",
      classification: :transient
    ), cause: error
  end

  private

  attr_reader :transaction
end
