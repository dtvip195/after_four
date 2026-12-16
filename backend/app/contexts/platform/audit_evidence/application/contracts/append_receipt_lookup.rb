module Platform
  module AuditEvidence
    module Application
      module Contracts
        AppendReceiptLookup = Data.define(:brand_id, :producer_key, :stable_attempt_key) do
          def initialize(brand_id:, producer_key:, stable_attempt_key:)
            values = [ brand_id, producer_key, stable_attempt_key ]
            unless values.all? { |value| value.instance_of?(String) && !value.empty? }
              raise ArgumentError, "append receipt lookup values must be nonempty Strings"
            end

            super
            freeze
          end
        end
      end
    end
  end
end
