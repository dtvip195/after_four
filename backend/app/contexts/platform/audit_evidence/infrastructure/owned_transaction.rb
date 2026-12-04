module Platform
  module AuditEvidence
    module Infrastructure
      class OwnedTransaction
        def initialize(record_class: Persistence::Record, isolation: nil)
          @record_class = record_class
          @isolation = isolation
        end

        def call
          record_class.connection_pool.with_connection do |connection|
            raise TransactionOwnershipMismatch if connection.transaction_open?

            capability = nil
            transaction_options = isolation ? { isolation: isolation } : {}
            connection.transaction(**transaction_options) do |transaction|
              capability = TransactionParticipationCapability.__send__(
                :issue,
                connection: connection,
                transaction: transaction
              )
              yield capability, connection, transaction
            ensure
              capability&.__send__(:invalidate!)
            end
          end
        end

        private

        attr_reader :record_class, :isolation
      end
    end
  end
end
