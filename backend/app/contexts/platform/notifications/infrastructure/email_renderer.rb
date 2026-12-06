module Platform
  module Notifications
    module Infrastructure
      class EmailRenderer
        def initialize(configuration: Platform::NotificationEmailConfiguration.new)
          @configuration = configuration
        end

        def render(intent:)
          message = intent.email_message
          raise Application::Errors::InvalidInput unless message

          mail = PlatformNotificationMailer.with(
            to: intent.recipient.email,
            from: configuration.from_address,
            subject: intent.title,
            preheader: message.preheader,
            headline: message.headline,
            body_lines: message.body_lines,
            action_label: message.action_label,
            action_url: message.action_url,
            event_reference: message.event_reference,
            occurred_at: intent.occurred_at
          ).event_message
          {
            "from" => configuration.from_address,
            "subject" => mail.subject,
            "html" => mail.html_part&.body&.decoded || mail.body.decoded,
            "text" => mail.text_part&.body&.decoded || mail.body.decoded,
            "tags" => [
              { "name" => "category", "value" => intent.category.first(50) },
              { "name" => "event", "value" => normalized_tag(intent.event_type) }
            ]
          }
        end

        private

        attr_reader :configuration

        def normalized_tag(value)
          value.gsub(/[^a-zA-Z0-9_-]/, "_").first(50)
        end
      end
    end
  end
end
