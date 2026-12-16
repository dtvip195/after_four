module Identity
  module Application
    module Ports
      module WorkforceIdentityAdministration
        def users(brand_ids:, limit: 500)
          raise NotImplementedError
        end

        def user(id:)
          raise NotImplementedError
        end

        def user_by_email(brand_id:, email:)
          raise NotImplementedError
        end

        def active_manager?(user_id:, brand_id:, branch_id:, now:)
          raise NotImplementedError
        end

        def transition_access(user_id:, brand_ids:, status:, owner_assignment_id:, now:)
          raise NotImplementedError
        end

        def issue_recovery(user_id:, brand_ids:, brand_id:, owner_identity_id:,
          owner_session_id:, assurance_reference:, command_intent_digest:, now:)
          raise NotImplementedError
        end

        def create_invited_identity(brand_id:, branch_id:, permission_profile_revision_id:,
          classification:, username:, email:, password:, password_confirmation:, employee_id:,
          owner_assignment_id:, owner_identity_id:, now:)
          raise NotImplementedError
        end

        def complete_recovery(token:, password:, password_confirmation:)
          raise NotImplementedError
        end
      end
    end
  end
end
