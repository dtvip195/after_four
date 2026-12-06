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

        def memberships(ids:, lock: false)
          raise NotImplementedError
        end

        def membership(id:, brand_id: nil, statuses: nil, suspension_proposal_id: nil, lock: false)
          raise NotImplementedError
        end

        def active_membership_count(brand_id:)
          raise NotImplementedError
        end

        def owners(ids:, lock: false)
          raise NotImplementedError
        end

        def owner(id:, lock: false)
          raise NotImplementedError
        end

        def membership_exists?(brand_id:, owner_identity_id:, statuses:)
          raise NotImplementedError
        end

        def execute_transition(proposal:, now:)
          raise NotImplementedError
        end

        def restore_emergency_membership(proposal:, now:)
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
