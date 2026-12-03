module Platform
  module AuditEvidence
    module Application
      class FindAppendReceipt
        def initialize(reader:)
          @reader = reader
        end

        def call(lookup:)
          unless lookup.is_a?(Contracts::AppendReceiptLookup)
            raise ArgumentError, "lookup must be an AppendReceiptLookup"
          end

          reader.find(lookup)
        rescue Ports::AppendReceiptReader::Unavailable
          raise Errors::StorageUnavailable
        end

        private

        attr_reader :reader
      end
    end
  end
end
