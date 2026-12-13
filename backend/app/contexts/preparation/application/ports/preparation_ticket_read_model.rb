module Preparation
  module Application
    module Ports
      module PreparationTicketReadModel
        TicketFact = Data.define(
          :id, :branch_id, :order_id, :order_number, :service_channel, :table_reference, :status, :item_count,
          :completed_item_count, :accepted_at, :started_at, :completed_at,
          :lock_version, :created_at, :updated_at
        ) do
          def initialize(service_channel: "takeaway", table_reference: nil, **attributes)
            super(service_channel: service_channel, table_reference: table_reference, **attributes)
          end
        end
        ItemFact = Data.define(
          :id, :product_name, :variant_name, :modifier_snapshot, :quantity, :note,
          :status, :started_at, :completed_at, :created_at, :updated_at
        )
        DetailFact = Data.define(
          :id, :branch_id, :order_id, :order_number, :service_channel, :table_reference, :status, :accepted_at,
          :started_at, :completed_at, :lock_version, :created_at, :updated_at, :items
        ) do
          def initialize(items:, service_channel: "takeaway", table_reference: nil, **attributes)
            super(
              items: items.dup.freeze, service_channel: service_channel,
              table_reference: table_reference, **attributes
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
        def find(**) = raise NotImplementedError
      end
    end
  end
end
