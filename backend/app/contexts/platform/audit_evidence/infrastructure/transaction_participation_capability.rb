module Platform
  module AuditEvidence
    module Infrastructure
      class TransactionParticipationCapability
        ISSUANCE_MARKER = Object.new.freeze
        private_constant :ISSUANCE_MARKER

        def self.issue(connection:, transaction:)
          new(connection: connection, transaction: transaction, issuance_marker: ISSUANCE_MARKER)
        end
        private_class_method :issue

        def initialize(connection:, transaction:, issuance_marker:)
          raise TransactionIdentityMismatch unless issuance_marker.equal?(ISSUANCE_MARKER)

          @pool = connection.pool
          @connection = connection
          @raw_connection = connection.raw_connection
          @transaction = transaction
          @transaction_identity = transaction_identity(transaction)
          @thread = Thread.current
          @fiber = Fiber.current
          @active = true
        end
        private_class_method :new

        def verify!(connection:, transaction:)
          valid = @active && @thread.equal?(Thread.current) && @fiber.equal?(Fiber.current) &&
            @pool.equal?(connection.pool) && @connection.equal?(connection) &&
            @raw_connection.equal?(connection.raw_connection) && @transaction.equal?(transaction) &&
            @transaction_identity == transaction_identity(transaction) && transaction.open?

          raise TransactionIdentityMismatch unless valid

          true
        end

        private

        def transaction_identity(transaction)
          transaction.respond_to?(:uuid) ? transaction.uuid : transaction.object_id
        end

        def initialize_copy(_source)
          raise TypeError, "TransactionParticipationCapability cannot be copied"
        end

        def invalidate!
          @active = false
        end
      end
    end
  end
end
