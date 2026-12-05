class PaymentTransactionAdapter
  include Payments::Application::Ports::UnitOfWork

  Context = Data.define(:capability, :connection, :transaction)

  def initialize(
    transaction: Platform::AuditEvidence::Infrastructure::ParticipatingTransaction.new
  )
    @transaction = transaction
  end

  def call
    transaction.call do |capability, connection, transaction_object|
      yield Context.new(capability:, connection:, transaction: transaction_object)
    end
  end

  private

  attr_reader :transaction
end
