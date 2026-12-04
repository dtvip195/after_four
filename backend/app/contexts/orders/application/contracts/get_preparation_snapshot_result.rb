module Orders
  module Application
    module Contracts
      class GetPreparationSnapshotResult
        STATUSES = %i[found not_found unsupported inconsistent unavailable].freeze
        attr_reader :status, :snapshot, :failure_reference

        class << self
          def found(snapshot) = new(status: :found, snapshot: snapshot)
          def not_found = new(status: :not_found)
          def unsupported = new(status: :unsupported)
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
    end
  end
end
