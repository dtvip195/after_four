module Inventory
  module Application
    module Contracts
      class Authorization
        UUID_PATTERN = Domain::RecipeVersion::UUID_PATTERN
        OPERATIONS = %i[read record manage approve cost_read].freeze
        AUTHORITY_KINDS = %i[permission_profile brand_ownership].freeze
        ISSUANCE_MARKER = Object.new.freeze
        private_constant :ISSUANCE_MARKER

        attr_reader :operation, :brand_id, :branch_id, :actor_id,
          :authority_kind, :capability, :session_id, :authorized_at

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
          operation:, brand_id:, branch_id:, actor_id:, authority_kind:,
          capability:, session_id:, authorized_at:, issuance_marker:
        )
          raise ArgumentError, "Inventory authorization is untrusted" unless issuance_marker.equal?(ISSUANCE_MARKER)
          raise ArgumentError, "Inventory operation is invalid" unless OPERATIONS.include?(operation)
          values = [ brand_id, branch_id, actor_id, session_id ]
          unless values.all? { |value| value.is_a?(String) && value.match?(UUID_PATTERN) }
            raise ArgumentError, "Inventory authorization identities are invalid"
          end
          raise ArgumentError, "Inventory authority is invalid" unless AUTHORITY_KINDS.include?(authority_kind)
          raise ArgumentError, "Inventory capability is invalid" unless capability.is_a?(String) && !capability.empty?
          raise ArgumentError, "Inventory authorization time is invalid" unless authorized_at.respond_to?(:to_time)

          @operation = operation
          @brand_id = brand_id.dup.freeze
          @branch_id = branch_id.dup.freeze
          @actor_id = actor_id.dup.freeze
          @authority_kind = authority_kind
          @capability = capability.dup.freeze
          @session_id = session_id.dup.freeze
          @authorized_at = authorized_at.to_time.utc
          @issuance_marker = issuance_marker
          freeze
        end

        def issued_with?(marker) = @issuance_marker.equal?(marker)

        def initialize_copy(_source)
          raise TypeError, "Inventory Authorization cannot be copied"
        end
      end
    end
  end
end
