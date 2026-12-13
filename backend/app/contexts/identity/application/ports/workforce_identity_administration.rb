module Identity
  module Application
    module Ports
      module WorkforceIdentityAdministration
        def users(organization_ids:, limit: 500)
          raise NotImplementedError
        end

        def user(id:)
          raise NotImplementedError
        end

        def user_by_email(organization_id:, email:)
          raise NotImplementedError
        end

        def active_manager?(user_id:, organization_id:, brand_id:, branch_id:, now:)
          raise NotImplementedError
        end

        def transition_access(user_id:, organization_ids:, status:, owner_membership_id:, now:)
          raise NotImplementedError
        end

        def issue_recovery(user_id:, organization_ids:, brand_id:, owner_identity_id:,
          owner_session_id:, assurance_reference:, command_intent_digest:, now:)
          raise NotImplementedError
        end

        def create_invited_identity(organization_id:, brand_id:, branch_id:, role_code:,
          username:, email:, password:, password_confirmation:, employee_id:,
          owner_membership_id:, now:)
          raise NotImplementedError
        end

        def complete_recovery(token:, password:, password_confirmation:)
          raise NotImplementedError
        end
      end
    end
  end
end
