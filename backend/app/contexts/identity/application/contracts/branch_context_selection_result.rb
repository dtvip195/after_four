module Identity
  module Application
    module Contracts
      BranchContextSelectionResult = Data.define(:status, :snapshot) do
        STATUSES = %i[selected stale denied].freeze

        def initialize(status:, snapshot: nil)
          raise ArgumentError, "invalid Branch context selection status" unless STATUSES.include?(status)
          super
        end

        STATUSES.each { |candidate| define_method("#{candidate}?") { status == candidate } }
      end
    end
  end
end
