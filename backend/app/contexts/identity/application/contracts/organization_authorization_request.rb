module Identity
  module Application
    module Contracts
      class OrganizationAuthorizationRequest
        attr_reader :context, :capability, :correlation_reference

        def initialize(context:, capability:, correlation_reference:)
          unless TrustedAuthorizationContext.trusted?(context)
            raise ArgumentError, "context must be a trusted authorization context"
          end
          unless Domain::ValueObjects::OrganizationCapability.registered?(capability)
            raise ArgumentError, "capability must be a registered OrganizationCapability"
          end
          unless correlation_reference.is_a?(SafeFailureReference)
            raise ArgumentError, "correlation_reference must be a SafeFailureReference"
          end

          @context = context
          @capability = capability
          @correlation_reference = correlation_reference
          freeze
        end
      end
    end
  end
end
