module Preparation
  module Application
    module UseCases
      class CompleteHandoff
        Result = Data.define(:snapshot, :replayed)

        def initialize(repository:, clock:)
          @repository = repository
          @clock = clock
        end

        def call(
          organization_id:, branch_id:, handoff_id:, actor_id:, linkage_basis:,
          confirmation_method:, expected_version:, idempotency_key:
        )
          key = valid_key(idempotency_key)
          existing = repository.find_event(
            branch_id: branch_id, event_type: "handed_over", idempotency_key: key
          )
          if existing
            return replay(
              existing, organization_id, branch_id, handoff_id, actor_id,
              linkage_basis, confirmation_method
            )
          end

          snapshot = repository.hand_over(
            organization_id: organization_id,
            branch_id: branch_id,
            handoff_id: handoff_id,
            actor_id: actor_id,
            linkage_basis: linkage_basis,
            confirmation_method: confirmation_method,
            expected_version: Integer(expected_version),
            idempotency_key: key,
            occurred_at: clock.call
          )
          Result.new(snapshot: snapshot, replayed: false)
        rescue Ports::HandoffRepository::DuplicateRequest
          existing = repository.find_event(
            branch_id: branch_id, event_type: "handed_over", idempotency_key: key
          )
          replay(
            existing, organization_id, branch_id, handoff_id, actor_id,
            linkage_basis, confirmation_method
          )
        end

        private

        attr_reader :repository, :clock

        def replay(
          event, organization_id, branch_id, handoff_id, actor_id,
          linkage_basis, confirmation_method
        )
          snapshot = repository.list(organization_id: organization_id, branch_id: branch_id)
            .find { |candidate| candidate.id == event&.handoff_id }
          unless snapshot && snapshot.id == handoff_id && event.actor_id == actor_id &&
              event.metadata["linkage_basis"] == linkage_basis &&
              event.metadata["confirmation_method"] == confirmation_method
            raise ArgumentError, "Handoff completion key has different input"
          end

          Result.new(snapshot: snapshot, replayed: true)
        end

        def valid_key(value)
          text = value.to_s
          raise ArgumentError, "Idempotency key is invalid" unless text.length.between?(16, 200)

          text
        end
      end
    end
  end
end
