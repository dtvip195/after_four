module Orders
  module Application
    module Contracts
      class CommandAuthorization
        OPERATIONS = %i[draft_create item_add item_update item_remove draft_reprice confirm].freeze
        UUID_FORMAT = Domain::Aggregates::Order::UUID_FORMAT
        ISSUANCE_MARKER = Object.new.freeze
        private_constant :ISSUANCE_MARKER

        attr_reader :operation, :actor_id, :organization_id, :branch_id, :session_id,
          :correlation_id, :authorized_at

        def self.trusted?(value, operation: nil)
          value.instance_of?(self) && value.frozen? &&
            value.__send__(:issued_with?, ISSUANCE_MARKER) &&
            (operation.nil? || value.operation == operation)
        end

        class << self
          private

          def issue(**attributes)
            new(**attributes, issuance_marker: ISSUANCE_MARKER)
          end

          private :new
        end

        private

        def initialize(
          operation:, actor_id:, organization_id:, branch_id:, session_id:,
          correlation_id:, authorized_at:, issuance_marker:
        )
          raise ArgumentError, "untrusted Order command authorization" unless issuance_marker.equal?(ISSUANCE_MARKER)
          raise ArgumentError, "Order command operation is not registered" unless OPERATIONS.include?(operation)

          @operation = operation
          @actor_id = uuid(actor_id)
          @organization_id = uuid(organization_id)
          @branch_id = uuid(branch_id)
          @session_id = uuid(session_id)
          @correlation_id = uuid(correlation_id)
          unless authorized_at.respond_to?(:to_time)
            raise ArgumentError, "Order command authorization time is required"
          end
          @authorized_at = authorized_at.to_time.utc.freeze
          @issuance_marker = issuance_marker
          freeze
        end

        def uuid(value)
          canonical = value.to_s.downcase
          raise ArgumentError, "Order command authorization identifiers must be UUIDs" unless canonical.match?(UUID_FORMAT)

          canonical.freeze
        end

        def issued_with?(marker)
          @issuance_marker.equal?(marker)
        end

        def initialize_copy(_source)
          raise TypeError, "CommandAuthorization cannot be copied"
        end
      end
    end
  end
end
