module Orders
  module Application
    module Ports
      module BranchBrandResolver
        Result = Data.define(:status, :brand_id, :failure_reference) do
          STATUSES = %i[found not_found inconsistent unavailable].freeze

          def self.found(brand_id) = new(status: :found, brand_id:, failure_reference: nil)
          def self.not_found = new(status: :not_found, brand_id: nil, failure_reference: nil)
          def self.inconsistent = new(status: :inconsistent, brand_id: nil, failure_reference: nil)
          def self.unavailable(reference) = new(status: :unavailable, brand_id: nil, failure_reference: reference)

          STATUSES.each { |candidate| define_method("#{candidate}?") { status == candidate } }
        end

        def resolve(branch_id:) = raise NotImplementedError
      end
    end
  end
end
