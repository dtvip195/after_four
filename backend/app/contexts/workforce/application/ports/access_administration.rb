module Workforce
  module Application
    module Ports
      module AccessAdministration
        def invitations(brand_id:, limit: 200)
          raise NotImplementedError
        end

        def create_invitation(attributes:)
          raise NotImplementedError
        end

        def invitation_by_token_digest(token_digest:, active_at:, lock: false)
          raise NotImplementedError
        end

        def accept_invitation(id:, user_id:, membership_id:, now:)
          raise NotImplementedError
        end

        def create_employee(brand_id:)
          raise NotImplementedError
        end

        def create_primary_assignment(brand_id:, employee_id:, branch_id:,
          owner_assignment_id:, now:)
          raise NotImplementedError
        end

        def cancel_invitation(id:, brand_id:, now:)
          raise NotImplementedError
        end

        def expire_invitations(now:)
          raise NotImplementedError
        end

        def delegations(brand_id:, limit: 200)
          raise NotImplementedError
        end

        def delegation(id:, manager_user_id:, brand_id:, active_at:, lock: false)
          raise NotImplementedError
        end

        def create_delegation(attributes:)
          raise NotImplementedError
        end

        def revoke_delegation(id:, brand_id:, reason:, now:)
          raise NotImplementedError
        end

        def expire_delegations(now:)
          raise NotImplementedError
        end

        def terminate_assignments(brand_id:, employee_ids:, approval_reference:,
          actor_reference:, now:)
          raise NotImplementedError
        end
      end
    end
  end
end
