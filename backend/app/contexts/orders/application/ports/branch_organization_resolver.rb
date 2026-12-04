module Orders
  module Application
    module Ports
      module BranchOrganizationResolver
        Result = Data.define(:status, :organization_id, :failure_reference) do
          STATUSES = %i[found not_found inconsistent unavailable].freeze

          def self.found(organization_id) = new(status: :found, organization_id:, failure_reference: nil)
          def self.not_found = new(status: :not_found, organization_id: nil, failure_reference: nil)
          def self.inconsistent = new(status: :inconsistent, organization_id: nil, failure_reference: nil)
          def self.unavailable(reference) = new(status: :unavailable, organization_id: nil, failure_reference: reference)

          STATUSES.each { |candidate| define_method("#{candidate}?") { status == candidate } }
        end

        def resolve(branch_id:) = raise NotImplementedError
      end
    end
  end
end
