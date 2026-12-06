require "uri"

module Platform
  module Notifications
    module Domain
      class EmailMessage
        attr_reader :preheader, :headline, :body_lines, :action_label, :action_url,
          :event_reference

        def initialize(preheader:, headline:, body_lines:, event_reference:,
          action_label: nil, action_url: nil)
          @preheader = bounded_text(preheader, 200)
          @headline = bounded_text(headline, 200)
          @body_lines = Array(body_lines).map { |line| bounded_text(line, 1_000) }.freeze
          raise ArgumentError, "email body must contain one to six lines" unless @body_lines.length.between?(1, 6)

          @event_reference = bounded_text(event_reference, 200)
          if action_label.nil? && action_url.nil?
            @action_label = nil
            @action_url = nil
          elsif action_label && action_url
            @action_label = bounded_text(action_label, 80)
            @action_url = valid_url(action_url)
          else
            raise ArgumentError, "email action label and URL must be supplied together"
          end
          freeze
        end

        private

        def bounded_text(value, maximum)
          result = String(value).strip
          raise ArgumentError, "email content is empty or too long" if result.empty? || result.length > maximum

          result.freeze
        end

        def valid_url(value)
          url = String(value)
          raise ArgumentError, "email action URL is too long" if url.length > 2_000
          uri = URI.parse(url)
          unless uri.is_a?(URI::HTTP) && uri.host && %w[http https].include?(uri.scheme)
            raise ArgumentError, "email action URL must be absolute HTTP(S)"
          end

          url.freeze
        rescue URI::InvalidURIError
          raise ArgumentError, "email action URL is invalid"
        end
      end
    end
  end
end
