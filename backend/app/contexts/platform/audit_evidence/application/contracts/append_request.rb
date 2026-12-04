module Platform
  module AuditEvidence
    module Application
      module Contracts
        class AppendRequest
          attr_reader :organization_reference, :actor_evidence, :producer_operation, :event_draft

          def initialize(organization_reference:, actor_evidence:, producer_operation:, event_draft:)
            valid_actor = actor_evidence.is_a?(Domain::HumanActorEvidence) ||
              actor_evidence.is_a?(Domain::SystemActorEvidence)
            unless organization_reference.is_a?(Domain::OrganizationReference) && valid_actor &&
                producer_operation.is_a?(Symbol) &&
                event_draft.is_a?(Domain::EventDraft)
              raise ArgumentError, "append request requires Audit-owned values"
            end

            @organization_reference = organization_reference
            @actor_evidence = actor_evidence
            @producer_operation = producer_operation
            @event_draft = event_draft
            freeze
          end
        end
      end
    end
  end
end
