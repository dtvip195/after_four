module Platform
  module Administration
    module Application
      module Contracts
        SupportAccessSnapshot = Data.define(
          :id,
          :brand_id,
          :status,
          :business_justification,
          :scope,
          :read_only,
          :starts_at,
          :expires_at,
          :approved_by_membership_id,
          :approved_at,
          :activated_at,
          :revoked_at,
          :revocation_reason,
          :created_at
        )
      end
    end
  end
end
