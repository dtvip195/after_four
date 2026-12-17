module Orders
  module Application
    module Ports
      module OrderReadModel
        Fact = Data.define(
          :id, :branch_id, :order_number, :channel, :table_reference, :status, :total_amount,
          :gross_total_amount, :loyalty_redemption_amount, :customer_profile_id, :currency_code,
          :lock_version, :created_at, :updated_at
        ) do
          def initialize(table_reference: nil, gross_total_amount: nil,
            loyalty_redemption_amount: 0, customer_profile_id: nil, **attributes)
            super(
              table_reference: table_reference,
              gross_total_amount: gross_total_amount || attributes.fetch(:total_amount),
              loyalty_redemption_amount: loyalty_redemption_amount,
              customer_profile_id: customer_profile_id,
              **attributes
            )
          end
        end
        ItemFact = Data.define(
          :id, :category_id, :category_name, :product_id, :product_name, :variant_id,
          :variant_name, :modifier_snapshot, :price_version_id,
          :publication_decision_reference, :unit_price_amount, :quantity,
          :line_total_amount, :currency_code, :menu_revision, :quote_evaluated_at,
          :quote_accepted_at, :quote_evidence_fingerprint, :note, :confirmed_at
        )
        DetailFact = Data.define(
          :id, :branch_id, :order_number, :channel, :table_reference, :status, :total_amount,
          :gross_total_amount, :loyalty_redemption_amount, :customer_profile_id, :currency_code,
          :lock_version, :confirmed_at, :payment_expires_at, :items, :created_at, :updated_at
        ) do
          def initialize(table_reference: nil, gross_total_amount: nil,
            loyalty_redemption_amount: 0, customer_profile_id: nil, **attributes)
            super(
              table_reference: table_reference,
              gross_total_amount: gross_total_amount || attributes.fetch(:total_amount),
              loyalty_redemption_amount: loyalty_redemption_amount,
              customer_profile_id: customer_profile_id,
              **attributes
            )
          end
        end

        class ListResult
          STATUSES = %i[found inconsistent unavailable].freeze
          attr_reader :status, :facts, :failure_reference

          class << self
            def found(facts:) = new(status: :found, facts: facts)
            def inconsistent = new(status: :inconsistent)
            def unavailable(reference) = new(status: :unavailable, failure_reference: reference)
          end

          STATUSES.each { |candidate| define_method("#{candidate}?") { status == candidate } }

          private

          def initialize(status:, facts: nil, failure_reference: nil)
            @status = status
            @facts = facts&.dup&.freeze
            @failure_reference = failure_reference
            freeze
          end
        end

        class FindResult
          STATUSES = %i[found not_found inconsistent unavailable].freeze
          attr_reader :status, :fact, :failure_reference

          class << self
            def found(fact) = new(status: :found, fact: fact)
            def not_found = new(status: :not_found)
            def inconsistent = new(status: :inconsistent)
            def unavailable(reference) = new(status: :unavailable, failure_reference: reference)
          end

          STATUSES.each { |candidate| define_method("#{candidate}?") { status == candidate } }

          private

          def initialize(status:, fact: nil, failure_reference: nil)
            @status = status
            @fact = fact
            @failure_reference = failure_reference
            freeze
          end
        end

        def list(**) = raise NotImplementedError
        def list_for_customer(**) = raise NotImplementedError
        def find(**) = raise NotImplementedError
      end
    end
  end
end
