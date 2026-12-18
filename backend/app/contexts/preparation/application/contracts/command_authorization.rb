module Preparation
  module Application
    module Contracts
      class CommandAuthorization
        OPERATIONS = %i[item_start item_complete ticket_complete].freeze
        CAPABILITY = "pos.preparation.work.execute".freeze
        AUTHORITY_KINDS = %i[permission_profile brand_ownership].freeze
        ISSUANCE_MARKER = Object.new.freeze
        private_constant :ISSUANCE_MARKER

        attr_reader :operation, :actor_id, :brand_id, :branch_id, :session_id,
          :correlation_id, :capability, :authority_kind, :membership_reference,
          :employee_reference, :assurance_reference, :authorized_at, :visibility_scope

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
          operation:, actor_id:, brand_id:, branch_id:, session_id:,
          correlation_id:, capability:, authority_kind:, membership_reference:,
          employee_reference:, assurance_reference:, authorized_at:, visibility_scope:, issuance_marker:
        )
          unless issuance_marker.equal?(ISSUANCE_MARKER)
            raise ArgumentError, "untrusted Preparation command authorization"
          end
          unless OPERATIONS.include?(operation)
            raise ArgumentError, "Preparation command operation is not registered"
          end
          raise ArgumentError, "Preparation command capability is invalid" unless capability == CAPABILITY
          unless AUTHORITY_KINDS.include?(authority_kind)
            raise ArgumentError, "Preparation command authority kind is invalid"
          end

          @operation = operation
          @actor_id = uuid(actor_id)
          @brand_id = uuid(brand_id)
          @branch_id = uuid(branch_id)
          @session_id = uuid(session_id)
          @correlation_id = uuid(correlation_id)
          @capability = capability.dup.freeze
          @authority_kind = authority_kind
          @membership_reference = uuid(membership_reference)
          @employee_reference = optional_uuid(employee_reference)
          @assurance_reference = optional_uuid(assurance_reference)
          unless authorized_at.respond_to?(:to_time)
            raise ArgumentError, "Preparation command authorization time is required"
          end
          @authorized_at = authorized_at.to_time.utc.freeze
          unless visibility_scope.instance_of?(OrderVisibilityScope) && visibility_scope.branch_id == @branch_id
            raise ArgumentError, "Preparation visibility scope is invalid"
          end
          @visibility_scope = visibility_scope
          @issuance_marker = issuance_marker
          freeze
        end

        def uuid(value)
          canonical = value.to_s.downcase
          unless canonical.match?(BranchReference::UUID_PATTERN)
            raise ArgumentError, "Preparation command authorization identifiers must be UUIDs"
          end

          canonical.freeze
        end

        def optional_uuid(value)
          value.nil? ? nil : uuid(value)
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
