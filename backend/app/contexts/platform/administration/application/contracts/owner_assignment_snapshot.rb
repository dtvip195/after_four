module Platform
  module Administration
    module Application
      module Contracts
        OwnerAssignmentSnapshot = Data.define(
          :id, :owner_identity_id, :brand_id, :status,
          :assigned_at, :suspended_at, :ended_at, :owner
        )
      end
    end
  end
end
