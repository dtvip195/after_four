module Platform
  module AuditEvidence
    module Application
      class Append
        def initialize(registration_registry:, appender:, identifier_source:)
          @registration_registry = registration_registry
          @appender = appender
          @identifier_source = identifier_source
        end

        def call(request:)
          raise ArgumentError, "request must be an AppendRequest" unless request.is_a?(Contracts::AppendRequest)

          registration = registration_registry.fetch(request.producer_operation)
          raise Errors::EventNotApproved unless registration.is_a?(Domain::Registration)

          appender.append(event_id: identifier_source.call, registration: registration, request: request)
        end

        private

        attr_reader :registration_registry, :appender, :identifier_source
      end
    end
  end
end
