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
          assignment = nil
          repository.transaction do
            now = clock.call
            assignment = repository.accept_invitation(
              token:,
              owner_identifier:,
              password:,
              now:
            )
            next unless assignment

            audit_log.append!(
              actor_type: "brand_owner",
              actor_id: assignment.owner_identity_id,
              session_id: nil,
              action: "owner.invitation.accepted",
              target_type: "owner_brand_assignment",
              target_id: assignment.id,
              outcome: "succeeded",
              correlation_id: SecureRandom.uuid,
              policy_version: policy_version(assignment),
              metadata: { brand_id: assignment.brand_id },
              occurred_at: now,
              recorded_at: now
            )
          end
          return Result.new(success?: false, assignment: nil, error_code: "invalid_invitation") unless assignment

          Result.new(success?: true, assignment: assignment.to_h, error_code: nil)
        rescue Errors::OwnerInvitationConflict
          Result.new(success?: false, assignment: nil, error_code: "invitation_conflict")
        end

        private

        attr_reader :repository, :audit_log, :clock

        def policy_version(assignment)
          return Domain::Policies::PlatformRootOwnerAdmissionPolicy::VERSION if
            assignment.assigned_by_type == "platform_root"

          Domain::Policies::EqualOwnerGovernancePolicy::VERSION
        end
      end
    end
  end
end
