module Loyalty
  module Application
    module Contracts
      class Authorization
        OPERATIONS = %i[read redeem adjust_request adjust_approve].freeze
        attr_reader :operation, :organization_id, :branch_id, :actor_id, :authority_kind,
          :capability, :session_id, :authorized_at

        def self.trusted?(candidate, operation:)
          candidate.instance_of?(self) && candidate.operation == operation
        end

        def initialize(operation:, organization_id:, branch_id:, actor_id:, authority_kind:,
          capability:, session_id:, authorized_at:)
          raise ArgumentError unless OPERATIONS.include?(operation)
          @operation = operation
          @organization_id = organization_id.to_s.downcase.freeze
          @branch_id = branch_id.to_s.downcase.freeze
          @actor_id = actor_id.to_s.downcase.freeze
          @authority_kind = authority_kind
          @capability = capability.to_s.freeze
          @session_id = session_id.to_s.downcase.freeze
          @authorized_at = authorized_at
          freeze
        end
        private_class_method :new

        class << self
          private

          def issue(**attributes) = new(**attributes)
        end
      end
    end
  end
end
