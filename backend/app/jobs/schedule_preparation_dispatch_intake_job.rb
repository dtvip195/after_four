class SchedulePreparationDispatchIntakeJob < ApplicationJob
  BATCH_SIZE = 100

  queue_as :default

  def perform
    OutboxEvent.where(
      event_type: "preparation.dispatch_requested",
      status: "pending",
      available_at: ..Time.current
    ).order(:available_at, :id).limit(BATCH_SIZE).pluck(:id).each do |event_id|
      ConsumePreparationDispatchOutboxJob.perform_later(event_id.to_s, SecureRandom.uuid)
    end
  end
end
