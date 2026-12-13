module Preparation
  module Domain
    module Aggregates
      class Handoff
        STATUSES = %w[ready handed_over].freeze
        EVIDENCE_PAIRS = {
          "order_reference" => "verbal_order_match",
          "table_reference" => "table_presence"
        }.freeze

        attr_reader :id, :ticket_id, :order_id, :branch_id, :status, :ready_by_actor_id,
          :ready_at, :handed_over_by_actor_id, :handed_over_at, :linkage_basis,
          :confirmation_method, :lock_version

        def self.ready(id:, ticket_id:, order_id:, branch_id:, ready_by_actor_id:, ready_at:)
          new(
            id:, ticket_id:, order_id:, branch_id:, status: "ready", ready_by_actor_id:,
            ready_at:, handed_over_by_actor_id: nil, handed_over_at: nil,
            linkage_basis: nil, confirmation_method: nil, lock_version: 0
          )
        end

        def initialize(**attributes)
          attributes.each { |name, value| instance_variable_set("@#{name}", value) }
          raise ArgumentError, "Handoff status is invalid" unless STATUSES.include?(status)
        end

        def hand_over(actor_id:, linkage_basis:, confirmation_method:, expected_version:, now:)
          unless status == "ready"
            raise Errors::RuleViolation.new("invalid_state_transition", "Handoff is already complete")
          end
          unless expected_version == lock_version
            raise Errors::RuleViolation.new(
              "concurrent_modification",
              "Handoff version is stale",
              details: { current_version: lock_version }
            )
          end
          unless EVIDENCE_PAIRS[linkage_basis] == confirmation_method
            raise Errors::RuleViolation.new(
              "handoff_evidence_invalid",
              "Recipient handoff evidence is incomplete or conflicting"
            )
          end

          @status = "handed_over"
          @handed_over_by_actor_id = actor_id
          @handed_over_at = now
          @linkage_basis = linkage_basis
          @confirmation_method = confirmation_method
          @lock_version += 1
          self
        end
      end
    end
  end
end
