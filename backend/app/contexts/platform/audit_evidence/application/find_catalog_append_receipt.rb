module Platform
  module AuditEvidence
    module Application
      class FindCatalogAppendReceipt
        def initialize(reader:)
          @reader = reader
        end

        def call(lookup:)
          unless lookup.is_a?(Contracts::CatalogAppendReceiptLookup)
            raise ArgumentError, "lookup must be a CatalogAppendReceiptLookup"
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
