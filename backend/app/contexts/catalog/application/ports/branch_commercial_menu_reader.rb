module Catalog
  module Application
    module Ports
      module BranchCommercialMenuReader
        Item = Data.define(:variant_id, :position, :assortment_id)

        class Result
          STATUSES = %i[found not_found inconsistent unavailable].freeze

          attr_reader :status, :items, :failure_reference

          class << self
            def found(items:) = new(status: :found, items: items.dup.freeze)
            def not_found = new(status: :not_found)
            def inconsistent = new(status: :inconsistent)
            def unavailable(reference) = new(status: :unavailable, failure_reference: reference)
          end

          STATUSES.each { |candidate| define_method("#{candidate}?") { status == candidate } }

          private

          def initialize(status:, items: nil, failure_reference: nil)
            @status = status
            @items = items
            @failure_reference = failure_reference
            freeze
          end
        end

        def read(**) = raise NotImplementedError
      end
    end
  end
end
