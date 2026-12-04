class SchedulePreparationDispatchIntakeJob < ApplicationJob
  BATCH_SIZE = 100

  queue_as :default

  def perform
    OutboxEvent.where(
      event_type: "preparation.dispatch_requested",
      status: "pending",
      available_at: ..Time.current
    ).where(eligible_attempt_sql).order(:available_at, :id).limit(BATCH_SIZE).pluck(:id).each do |event_id|
      ConsumePreparationDispatchOutboxJob.perform_later(event_id.to_s, SecureRandom.uuid)
    end
  end

  private

  def eligible_attempt_sql
    <<~SQL.squish
      NOT EXISTS (
        SELECT 1 FROM preparation_dispatch_attempts AS attempts
         WHERE attempts.preparation_dispatch_id = outbox_events.aggregate_id
      ) OR EXISTS (
        SELECT 1 FROM preparation_dispatch_attempts AS latest
         WHERE latest.preparation_dispatch_id = outbox_events.aggregate_id
           AND latest.attempt_number = (
             SELECT max(numbered.attempt_number)
               FROM preparation_dispatch_attempts AS numbered
              WHERE numbered.preparation_dispatch_id = outbox_events.aggregate_id
           )
           AND outbox_events.available_at > COALESCE(latest.completed_at, latest.started_at)
      )
    SQL
  end
end
