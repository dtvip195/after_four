module Platform
  module AuditEvidence
    module Application
      module Contracts
        AppendReceiptLookup = Data.define(:organization_id, :producer_key, :stable_attempt_key) do
          def initialize(organization_id:, producer_key:, stable_attempt_key:)
            values = [ organization_id, producer_key, stable_attempt_key ]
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
