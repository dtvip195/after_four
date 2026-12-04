module Platform
  module AuditEvidence
    module Application
      module Ports
        module AppendReceiptReader
          class Unavailable < StandardError; end

          def find(_lookup)
            raise NotImplementedError
          end
        end
      end
    end
  end
end
