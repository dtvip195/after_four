module Operations
  module Application
    module Ports
      module PrintableDocumentSource
        Document = Data.define(:source_kind, :source_id, :source_number, :snapshot)

        class NotFound < StandardError; end
        class NotPrintable < StandardError; end

        def fetch(**) = raise NotImplementedError
      end
    end
  end
end
