module Api
  module V1
    class PaymentActivityCursorCodec
      class InvalidCursor < StandardError; end

      PURPOSE = "pos-payment-activity-v1".freeze
      PAYLOAD_KEYS = %w[branch_id cursor order_id version].freeze
      CURSOR_KEYS = %w[activity_type id occurred_at].freeze

      def initialize(encryptor: default_encryptor)
        @encryptor = encryptor
      end

      def encode(cursor:, branch_id:, order_id:)
        return unless cursor
        unless cursor.instance_of?(Payments::Application::Contracts::PaymentActivityCursor)
          raise InvalidCursor
        end

        encryptor.encrypt_and_sign(
          {
            "version" => 1,
            "branch_id" => branch_id,
            "order_id" => order_id,
            "cursor" => {
              "occurred_at" => cursor.occurred_at.iso8601(6),
              "activity_type" => cursor.activity_type,
              "id" => cursor.id
            }
          },
          purpose: PURPOSE
        )
      rescue ActiveSupport::MessageEncryptor::InvalidMessage, ArgumentError, TypeError
        raise InvalidCursor
      end

      def decode(token:, branch_id:, order_id:)
        raise InvalidCursor unless token.is_a?(String) && token.present?

        payload = encryptor.decrypt_and_verify(token, purpose: PURPOSE)
        validate_payload!(payload, branch_id: branch_id, order_id: order_id)
        Payments::Application::Contracts::PaymentActivityCursor.new(
          occurred_at: Time.iso8601(payload.fetch("cursor").fetch("occurred_at")),
          activity_type: payload.fetch("cursor").fetch("activity_type"),
          id: payload.fetch("cursor").fetch("id")
        )
      rescue ActiveSupport::MessageEncryptor::InvalidMessage, KeyError, ArgumentError, TypeError
        raise InvalidCursor
      end

      private

      attr_reader :encryptor

      def default_encryptor
        key_length = ActiveSupport::MessageEncryptor.key_len("aes-256-gcm")
        key = Rails.application.key_generator.generate_key("pos-payment-activity-cursor", key_length)
        ActiveSupport::MessageEncryptor.new(
          key,
          cipher: "aes-256-gcm",
          serializer: JSON,
          url_safe: true
        )
      end

      def validate_payload!(payload, branch_id:, order_id:)
        raise InvalidCursor unless payload.is_a?(Hash) && payload.keys.sort == PAYLOAD_KEYS
        raise InvalidCursor unless payload.fetch("version") == 1
        raise InvalidCursor unless payload.fetch("branch_id") == branch_id
        raise InvalidCursor unless payload.fetch("order_id") == order_id

        cursor = payload.fetch("cursor")
        raise InvalidCursor unless cursor.is_a?(Hash) && cursor.keys.sort == CURSOR_KEYS
      end
    end
  end
end
