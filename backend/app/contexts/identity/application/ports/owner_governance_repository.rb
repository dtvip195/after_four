module Identity
  module Application
    module Ports
      module OwnerGovernanceRepository
        def transaction
          raise NotImplementedError
        end

        def due_proposal_ids(now:, statuses:, limit:)
          raise NotImplementedError
        end

        def proposal(id:, lock: false)
          raise NotImplementedError
        end

        def list_proposals(brand_id: nil, limit: 200)
          raise NotImplementedError
        end

        def update_proposal(id:, attributes:)
          raise NotImplementedError
        end

        def create_proposal(attributes:)
          raise NotImplementedError
        end

        def owner_decisions(proposal_id:, decision:)
          raise NotImplementedError
        end

        def root_decision(proposal_id:)
          raise NotImplementedError
        end

        def decisions(proposal_id:)
          raise NotImplementedError
        end

        def create_decision(attributes:)
          raise NotImplementedError
        end

        def policy(id:)
          raise NotImplementedError
        end

        def current_policy(version:, status:)
          raise NotImplementedError
        end

        def assignments(ids:, lock: false)
          raise NotImplementedError
        end

        def assignment(id:, brand_id: nil, statuses: nil, suspension_proposal_id: nil, lock: false)
          raise NotImplementedError
        end

        def active_assignment_count(brand_id:)
          raise NotImplementedError
        end

        def active_assignments(brand_id:, lock: false)
          raise NotImplementedError
        end

        def owners(ids:, lock: false)
          raise NotImplementedError
        end

        def owner(id:, lock: false)
          raise NotImplementedError
        end

        def assignment_exists?(brand_id:, owner_identity_id:, statuses:)
          raise NotImplementedError
        end

        def issue_owner_admission_invitation(brand_id:, owner_identity_id:, root_identity_id:,
          policy_version:, now:)
          raise NotImplementedError
        end

        def revoke_root_invitation(id:, root_identity_id:, now:)
          raise NotImplementedError
        end

        def accept_invitation(token:, owner_identifier:, password:, now:)
          raise NotImplementedError
        end

        def execute_transition(proposal:, now:)
          raise NotImplementedError
        end

        def restore_emergency_assignment(proposal:, now:)
          raise NotImplementedError
        end

        def participants(proposal:)
          raise NotImplementedError
        end

        def append_notification_ids(proposal_id:, notification_ids:)
          raise NotImplementedError
        end
      end
    end
  end
end
