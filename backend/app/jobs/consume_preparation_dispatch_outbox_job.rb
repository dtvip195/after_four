class ConsumePreparationDispatchOutboxJob < ApplicationJob
  queue_as :default

  def perform(outbox_event_id, attempt_id, lease_token)
    PreparationComposition.heartbeat_dispatch_attempt(
      attempt_id: attempt_id,
      lease_token: lease_token
    )
    PreparationComposition.accept_dispatch(
      outbox_event_id: outbox_event_id,
      attempt_id: attempt_id,
      lease_token: lease_token
    )
  end
end
