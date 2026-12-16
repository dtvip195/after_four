module Identity
  module Application
    module Ports
      module WorkforceMembershipAdministration
        def for_users(user_ids:)
          raise NotImplementedError
        end

        def active_capability?(user_id:, brand_id:, branch_id:, capability_code:)
          raise NotImplementedError
        end

        def end_for_user(user_id:, brand_id:, statuses:, ended_at:, end_reason:)
          raise NotImplementedError
        end

        def create(brand_id:, branch_id:, user_id:, permission_profile_revision_id:,
          assigned_at:, assigned_by_owner_identity_id:)
          raise NotImplementedError
        end
      end
    end
  end
end
