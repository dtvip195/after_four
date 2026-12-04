class SchedulePreparationDispatchIntakeJob < ApplicationJob
  BATCH_SIZE = 100

  queue_as :default

  def perform
    PreparationComposition.schedule_dispatch_intake_use_case.call(limit: BATCH_SIZE).each do |work|
      ConsumePreparationDispatchOutboxJob.perform_later(
        work.outbox_event_id,
        work.attempt_id,
        work.lease_token
      )
    end
  end
end
