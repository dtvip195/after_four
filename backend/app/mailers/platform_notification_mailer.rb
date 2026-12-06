class PlatformNotificationMailer < ApplicationMailer
  def event_message
    @preheader = params.fetch(:preheader)
    @headline = params.fetch(:headline)
    @body_lines = params.fetch(:body_lines)
    @action_label = params[:action_label]
    @action_url = params[:action_url]
    @event_reference = params.fetch(:event_reference)
    @occurred_at = params.fetch(:occurred_at)

    mail(
      to: params.fetch(:to),
      from: params.fetch(:from),
      subject: params.fetch(:subject)
    )
  end
end
