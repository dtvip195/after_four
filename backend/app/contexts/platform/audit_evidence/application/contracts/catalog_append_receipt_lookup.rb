module Platform
  module AuditEvidence
    module Application
      module Contracts
        CatalogAppendReceiptLookup = Data.define(
          :brand_id, :actor_id, :target_type, :target_id, :operation, :stable_attempt_key
        ) do
          def initialize(brand_id:, actor_id:, target_type:, target_id:, operation:, stable_attempt_key:)
            values = [ brand_id, actor_id, target_type, target_id, operation, stable_attempt_key ]
            unless values.all? { |value| value.instance_of?(String) && !value.empty? }
              raise ArgumentError, "Catalog append receipt lookup values must be nonempty Strings"
            end

            super
            freeze
          end
        end
      end
    end
  end
end
