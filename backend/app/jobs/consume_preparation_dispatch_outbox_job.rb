class ConsumePreparationDispatchOutboxJob < ApplicationJob
  class RetryableIntakeFailure < StandardError; end

  queue_as :default

  retry_on RetryableIntakeFailure, wait: :polynomially_longer, attempts: 8

  def perform(outbox_event_id, system_invocation_id)
    PreparationComposition.accept_dispatch(
      outbox_event_id: outbox_event_id,
      system_invocation_id: system_invocation_id,
      attempt_key: "#{system_invocation_id}/#{executions}"
    )
  rescue Preparation::Application::Errors::DispatchIntakeFailure => error
    if error.classification == :transient
      raise RetryableIntakeFailure, error.code, cause: error
    end

    raise
  end
end
