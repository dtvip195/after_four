module Platform
  module AuditEvidence
    module Infrastructure
      class ParticipatingTransaction
        def initialize(record_class: Persistence::Record, isolation: nil)
          @record_class = record_class
          @isolation = isolation
        end

        def call
          record_class.connection_pool.with_connection do |connection|
            return participate(connection) { |*arguments| yield(*arguments) } if connection.transaction_open?

            OwnedTransaction.new(record_class: record_class, isolation: isolation).call do |*arguments|
              yield(*arguments)
            end
          end
        end

        private

        attr_reader :record_class, :isolation

        def participate(connection)
          ensure_isolation!(connection) if isolation
          connection.transaction(requires_new: true) do |transaction|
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

        def ensure_isolation!(connection)
          actual = connection.select_value("SHOW transaction_isolation")
          required = isolation.to_s.tr("_", " ")
          raise TransactionIsolationMismatch unless actual == required
        end
      end
    end
  end
end
