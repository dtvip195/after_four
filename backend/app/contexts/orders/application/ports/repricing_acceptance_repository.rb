module Orders
  module Application
    module Ports
      module RepricingAcceptanceRepository
        Acceptance = Data.define(
          :id,
          :transition_id,
          :organization_id,
          :branch_id,
          :order_id,
          :order_item_id,
          :operation_type,
          :idempotency_key,
          :acceptance_sequence,
          :before_price_version_id,
          :after_price_version_id,
          :before_evidence_fingerprint,
          :after_evidence_fingerprint,
          :before_unit_price_amount,
          :after_unit_price_amount,
          :before_publication_decision_reference,
          :after_publication_decision_reference,
          :currency_code,
          :quantity,
          :before_quantity,
          :after_quantity,
          :actor_id,
          :accepted_at,
          :correlation_id,
          :operation_receipt_id,
          :session_id,
          :capability,
          :authority_kind,
          :role_assignment_reference,
          :employee_reference,
          :assurance_reference,
          :request_fingerprint,
          :before_state_digest,
          :after_state_digest,
          :audit_event_id,
          :producer_key,
          :event_type,
          :event_version
        ) do
          def initialize(
            transition_id: nil, organization_id: nil, before_quantity: nil,
            after_quantity: nil, operation_receipt_id: nil, session_id: nil,
            capability: nil, authority_kind: nil, role_assignment_reference: nil,
            employee_reference: nil, assurance_reference: nil, request_fingerprint: nil,
            before_state_digest: nil, after_state_digest: nil, audit_event_id: nil,
            producer_key: nil, event_type: nil, event_version: nil, **attributes
          )
            super(
              transition_id: transition_id || attributes.fetch(:id),
              organization_id:, before_quantity: before_quantity || attributes.fetch(:quantity),
              after_quantity: after_quantity || attributes.fetch(:quantity), operation_receipt_id:,
              session_id:, capability:, authority_kind:, role_assignment_reference:,
              employee_reference:, assurance_reference:, request_fingerprint:,
              before_state_digest:, after_state_digest:, audit_event_id:, producer_key:,
              event_type:, event_version:, **attributes
            )
          end
        end

        def next_sequence_for(order_item_id:)
          raise NotImplementedError
        end

        def append_all(_acceptances)
          raise NotImplementedError
        end
      end
    end
  end
end
