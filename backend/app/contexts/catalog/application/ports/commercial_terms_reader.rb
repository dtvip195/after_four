module Catalog
  module Application
    module Ports
      module CommercialTermsReader
        class Result
          STATUSES = %i[found not_found inconsistent unavailable].freeze

          attr_reader :status, :snapshot, :failure_reference

          class << self
            def found(snapshot) = new(status: :found, snapshot:)
            def not_found = new(status: :not_found)
            def inconsistent = new(status: :inconsistent)
            def unavailable(reference) = new(status: :unavailable, failure_reference: reference)
          end

          STATUSES.each { |candidate| define_method("#{candidate}?") { status == candidate } }

          private

          def initialize(status:, snapshot: nil, failure_reference: nil)
            @status = status
            @snapshot = snapshot
            @failure_reference = failure_reference
            freeze
          end
        end

        def read(**) = raise NotImplementedError
      end
    end
  end
end
