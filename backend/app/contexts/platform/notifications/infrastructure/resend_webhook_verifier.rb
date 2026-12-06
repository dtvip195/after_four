require "digest"
require "json"
require "time"

module Platform
  module Notifications
    module Infrastructure
      class ResendWebhookVerifier
        include Application::Ports::WebhookVerifier

        def initialize(secret: -> { ENV["RESEND_WEBHOOK_SIGNING_SECRET"] })
          @secret = secret
        end

        def verify(payload:, headers:)
          normalized_headers = {
            svix_id: required_header(headers, "svix-id"),
            svix_timestamp: required_header(headers, "svix-timestamp"),
            svix_signature: required_header(headers, "svix-signature")
          }
          signing_secret = secret.call.to_s
          raise Application::Errors::InvalidWebhook if signing_secret.empty?

          Resend::Webhooks.verify(
            payload:,
            headers: normalized_headers,
            webhook_secret: signing_secret
          )
          parsed = JSON.parse(payload)
          data = parsed.fetch("data")
          Application::Contracts::ProviderEvent.new(
            provider: "resend",
            provider_event_id: normalized_headers.fetch(:svix_id),
            provider_message_id: data["email_id"]&.to_s,
            event_type: parsed.fetch("type").to_s,
            occurred_at: Time.iso8601(parsed.fetch("created_at").to_s),
            payload_digest: Digest::SHA256.hexdigest(payload)
          )
        rescue Application::Errors::InvalidWebhook
          raise
        rescue StandardError
          raise Application::Errors::InvalidWebhook
        end

        private

        attr_reader :secret

        def required_header(headers, name)
          value = headers[name] || headers[name.upcase] || headers[name.tr("-", "_")]
          raise Application::Errors::InvalidWebhook if value.to_s.empty?

          value.to_s
        end
      end
    end
  end
end
