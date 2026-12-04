module Catalog
  module Application
    module Contracts
      class ListBranchCommercialMenuResult
        STATUSES = %i[found not_found inconsistent unavailable invalid snapshot_changed].freeze

        attr_reader :status, :page, :failure_reference

        class << self
          def found(page) = new(status: :found, page:)
          def not_found = new(status: :not_found)
          def inconsistent = new(status: :inconsistent)
          def unavailable(reference) = new(status: :unavailable, failure_reference: reference)
          def invalid = new(status: :invalid)
          def snapshot_changed = new(status: :snapshot_changed)
        end

        STATUSES.each { |candidate| define_method("#{candidate}?") { status == candidate } }

        private

        def initialize(status:, page: nil, failure_reference: nil)
          @status = status
          @page = page
          @failure_reference = failure_reference
          freeze
        end
      end
    end
  end
end
