module Orders
  module Application
    module Ports
      module CommercialQuoteGateway
        Quote = Data.define(
          :branch_id,
          :category_id,
          :category_name,
          :product_id,
          :product_name,
          :variant_id,
          :variant_name,
          :modifier_snapshot,
          :price_version_id,
          :publication_decision_reference,
          :unit_price_amount,
          :currency_code,
          :menu_revision,
          :evaluated_at,
          :evidence_fingerprint,
          :accepted
        ) do
          def accepted? = accepted
        end

        Result = Data.define(:status, :quote, :failure_reference) do
          STATUSES = %i[found not_found invalid inconsistent unavailable].freeze

          def initialize(status:, quote: nil, failure_reference: nil)
            raise ArgumentError, "commercial quote status is invalid" unless STATUSES.include?(status)

            super
          end

          def self.found(quote) = new(status: :found, quote: quote)
          def self.not_found = new(status: :not_found)
          def self.invalid = new(status: :invalid)
          def self.inconsistent = new(status: :inconsistent)
          def self.unavailable(reference) = new(status: :unavailable, failure_reference: reference)

          def found? = status == :found
          def unavailable? = status == :unavailable
        end

        def quote(authorization:, variant_id:, selections:, at:)
          raise NotImplementedError
        end
      end
    end
  end
end
