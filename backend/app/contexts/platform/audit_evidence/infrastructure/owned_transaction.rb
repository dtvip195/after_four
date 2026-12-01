module Platform
  module AuditEvidence
    module Infrastructure
      class OwnedTransaction
        def initialize(record_class: Persistence::Record)
          @record_class = record_class
        end

        def call
          record_class.connection_pool.with_connection do |connection|
            raise TransactionIdentityMismatch if connection.transaction_open?

            capability = nil
            connection.transaction do |transaction|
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

        attr_reader :record_class
      end
    end
  end
end
