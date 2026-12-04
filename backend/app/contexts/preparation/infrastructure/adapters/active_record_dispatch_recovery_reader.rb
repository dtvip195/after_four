module Preparation
  module Infrastructure
    module Adapters
      class ActiveRecordDispatchRecoveryReader
        include Application::Ports::DispatchRecoveryReader

        def list(limit:)
          Persistence::DispatchRecord.order(:requested_at, :id).limit(limit).map do |dispatch|
            event = OutboxEvent.find_by(
              event_type: "preparation.dispatch_requested",
              aggregate_type: "PreparationDispatch",
              aggregate_id: dispatch.id
            )
            ticket = Persistence::PreparationTicketRecord.find_by(
              preparation_dispatch_id: dispatch.id
            )
            attempt = dispatch.dispatch_attempt_records.order(attempt_number: :desc).first
            Application::Contracts::DispatchRecoveryCandidate.new(
              dispatch_id: dispatch.id.to_s,
              order_id: dispatch.order_id.to_s,
              branch_id: dispatch.branch_id.to_s,
              dispatch_status: dispatch.status,
              requested_at: dispatch.requested_at,
              outbox_event_id: event&.id&.to_s,
              outbox_status: event&.status,
              available_at: event&.available_at,
              ticket_id: ticket&.id&.to_s,
              attempt_number: attempt&.attempt_number,
              attempt_status: attempt&.status,
              attempt_started_at: attempt&.started_at,
              attempt_completed_at: attempt&.completed_at,
              failure_classification: attempt&.failure_classification,
              error_code: attempt&.error_code,
              failure_reference: attempt&.failure_reference&.to_s
            ).freeze
          end.freeze
        end
      end
    end
  end
end
