module Platform
  module Notifications
    module Domain
      class NotificationIntent
        SEVERITIES = %w[info important critical].freeze
        SAFE_ACTION_PATH = %r{\A/[A-Za-z0-9_./:-]*\z}

        attr_reader :recipient, :source_event_key, :event_type, :category, :severity,
          :title, :body, :action_path, :occurred_at, :metadata, :email_message

        def initialize(recipient:, source_event_key:, event_type:, category:, severity:,
          title:, body:, occurred_at:, action_path: nil, metadata: {}, email_message: nil)
          raise ArgumentError, "recipient must be typed" unless recipient.is_a?(Recipient)
          raise ArgumentError, "invalid notification severity" unless SEVERITIES.include?(String(severity))
          raise ArgumentError, "notification metadata must be a Hash" unless metadata.is_a?(Hash)
          raise ArgumentError, "email message must be typed" unless email_message.nil? || email_message.is_a?(EmailMessage)
          raise ArgumentError, "email delivery requires a recipient email" if email_message && recipient.email.nil?

          @recipient = recipient
          @source_event_key = bounded_text(source_event_key, 200)
          @event_type = bounded_text(event_type, 160)
          @category = bounded_text(category, 64)
          @severity = String(severity).freeze
          @title = bounded_text(title, 200)
          @body = bounded_text(body, 4_000)
          @action_path = normalize_action_path(action_path)
          @occurred_at = occurred_at.to_time.utc
          @metadata = deep_freeze(metadata.deep_stringify_keys)
          @email_message = email_message
          freeze
        end

        private

        def bounded_text(value, maximum)
          result = String(value).strip
          raise ArgumentError, "notification content is empty or too long" if result.empty? || result.length > maximum

          result.freeze
        end

        def normalize_action_path(value)
          return if value.nil?

          result = String(value)
          raise ArgumentError, "notification action path cannot contain query data" unless result.match?(SAFE_ACTION_PATH)
          raise ArgumentError, "notification action path is too long" if result.length > 500

          result.freeze
        end

        def deep_freeze(value)
          case value
          when Hash
            value.transform_values { |nested| deep_freeze(nested) }.freeze
          when Array
            value.map { |nested| deep_freeze(nested) }.freeze
          when String
            value.freeze
          else
            value.freeze
          end
        end
      end
    end
  end
end
