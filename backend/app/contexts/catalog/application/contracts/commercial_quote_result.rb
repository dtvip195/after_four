module Catalog
  module Application
    module Contracts
      class CommercialQuoteResult
        STATUSES = %i[found not_found inconsistent unavailable invalid].freeze

        attr_reader :status, :quote, :failure_reference

        class << self
          def found(quote) = new(status: :found, quote:)
          def not_found = new(status: :not_found)
          def inconsistent = new(status: :inconsistent)
          def unavailable(reference) = new(status: :unavailable, failure_reference: reference)
          def invalid = new(status: :invalid)
        end

        STATUSES.each { |candidate| define_method("#{candidate}?") { status == candidate } }

        private

        def initialize(status:, quote: nil, failure_reference: nil)
          @status = status
          @quote = quote
          @failure_reference = failure_reference
          freeze
        end
      end
    end
  end
end
