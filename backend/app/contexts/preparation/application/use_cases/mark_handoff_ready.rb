module Preparation
  module Application
    module UseCases
      class MarkHandoffReady
        Result = Data.define(:snapshot, :replayed)

        def initialize(repository:, id_generator:, clock:)
          @repository = repository
          @id_generator = id_generator
          @clock = clock
        end

        def call(organization_id:, branch_id:, ticket_id:, actor_id:, idempotency_key:)
          key = valid_key(idempotency_key)
          existing = repository.find_event(
            branch_id: branch_id, event_type: "ready_confirmed", idempotency_key: key
          )
          return replay(existing, organization_id, branch_id, ticket_id, actor_id) if existing

          snapshot = repository.mark_ready(
            organization_id: organization_id,
            branch_id: branch_id,
            ticket_id: ticket_id,
            actor_id: actor_id,
            idempotency_key: key,
            handoff_id: id_generator.call,
            occurred_at: clock.call
          )
          Result.new(snapshot: snapshot, replayed: false)
        rescue Ports::HandoffRepository::DuplicateRequest
          existing = repository.find_event(
            branch_id: branch_id, event_type: "ready_confirmed", idempotency_key: key
          )
          replay(existing, organization_id, branch_id, ticket_id, actor_id)
        end

        private

        attr_reader :repository, :id_generator, :clock

        def replay(event, organization_id, branch_id, ticket_id, actor_id)
          snapshot = repository.list(organization_id: organization_id, branch_id: branch_id)
            .find { |candidate| candidate.id == event&.handoff_id }
          unless snapshot && snapshot.ticket_id == ticket_id && event.actor_id == actor_id
            raise ArgumentError, "Handoff readiness key has different input"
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
