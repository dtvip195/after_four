module Identity
  module Application
    module UseCases
      class AcceptOwnerInvitation
        Result = Data.define(:success?, :assignment, :error_code)

        def initialize(repository:, audit_log:, clock: -> { Time.now.utc })
          @repository = repository
          @audit_log = audit_log
          @clock = clock
        end

        def call(token:, owner_identifier:, password:)
          now = clock.call
          assignment = repository.accept_invitation(
            token:,
            owner_identifier:,
            password:,
            now:
          )
          return Result.new(success?: false, assignment: nil, error_code: "invalid_invitation") unless assignment

          audit_log.append!(
            actor_type: "brand_owner",
            actor_id: assignment.owner_identity_id,
            session_id: nil,
            action: "owner.invitation.accepted",
            target_type: "owner_brand_assignment",
            target_id: assignment.id,
            outcome: "succeeded",
            correlation_id: SecureRandom.uuid,
            policy_version: Domain::Policies::EqualOwnerGovernancePolicy::VERSION,
            metadata: { brand_id: assignment.brand_id },
            occurred_at: now,
            recorded_at: now
          )
          Result.new(success?: true, assignment: assignment.to_h, error_code: nil)
        rescue Errors::OwnerInvitationConflict
          Result.new(success?: false, assignment: nil, error_code: "invitation_conflict")
        end

        private

        attr_reader :repository, :audit_log, :clock
      end
    end
  end
end
