module Platform
  module Notifications
    module Infrastructure
      class ResendEmailProvider
        include Application::Ports::EmailProvider

        def deliver(claim:)
          response = Resend::Emails.send(
            {
              from: claim.from_email,
              to: [ claim.recipient_email ],
              subject: claim.subject,
              html: claim.html,
              text: claim.text,
              tags: claim.tags
            },
            options: { idempotency_key: claim.idempotency_key }
          )
          provider_message_id = response[:id].to_s
          raise Application::Errors::ProviderUncertain, "provider response omitted message id" if provider_message_id.empty?

          Application::Contracts::DeliveryReceipt.new(provider_message_id:)
        rescue Resend::Error::RateLimitExceededError => error
          raise Application::Errors::ProviderRetryable, error.class.name
        rescue Resend::Error::ClientError, Resend::Error::InvalidRequestError => error
          raise Application::Errors::ProviderPermanent, error.class.name
        rescue Resend::Error::ServerError => error
          raise Application::Errors::ProviderRetryable, error.class.name
        rescue Net::OpenTimeout, Net::ReadTimeout, Timeout::Error, SocketError,
          Errno::ECONNRESET, Errno::ECONNREFUSED, EOFError => error
          raise Application::Errors::ProviderUncertain, error.class.name
        rescue Resend::Error => error
          raise Application::Errors::ProviderUncertain, error.class.name
        end
      end
    end
  end
end
