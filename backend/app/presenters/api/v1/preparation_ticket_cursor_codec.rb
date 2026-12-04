module Api
  module V1
    class PreparationTicketCursorCodec
      class InvalidCursor < StandardError; end

      PURPOSE = "pos-preparation-ticket-list-v1".freeze
      PAYLOAD_KEYS = %w[branch_id cursor status version].freeze
      CURSOR_KEYS = %w[created_at id].freeze

      def initialize(encryptor: default_encryptor)
        @encryptor = encryptor
      end

      def encode(cursor:, branch_id:, status:)
        return unless cursor
        unless cursor.instance_of?(Preparation::Application::Contracts::PreparationTicketCursor)
          raise InvalidCursor
        end

        encryptor.encrypt_and_sign(
          {
            "version" => 1,
            "branch_id" => branch_id,
            "status" => status,
            "cursor" => {
              "created_at" => cursor.created_at.iso8601(6),
              "id" => cursor.id
            }
          },
          purpose: PURPOSE
        )
      rescue ActiveSupport::MessageEncryptor::InvalidMessage, ArgumentError, TypeError
        raise InvalidCursor
      end

      def decode(token:, branch_id:, status:)
        raise InvalidCursor unless token.is_a?(String) && token.present?

        payload = encryptor.decrypt_and_verify(token, purpose: PURPOSE)
        validate_payload!(payload, branch_id: branch_id, status: status)
        Preparation::Application::Contracts::PreparationTicketCursor.new(
          created_at: Time.iso8601(payload.fetch("cursor").fetch("created_at")),
          id: payload.fetch("cursor").fetch("id")
        )
      rescue ActiveSupport::MessageEncryptor::InvalidMessage, KeyError, ArgumentError, TypeError
        raise InvalidCursor
      end

      private

      attr_reader :encryptor

      def default_encryptor
        key_length = ActiveSupport::MessageEncryptor.key_len("aes-256-gcm")
        key = Rails.application.key_generator.generate_key("pos-preparation-ticket-list-cursor", key_length)
        ActiveSupport::MessageEncryptor.new(
          key,
          cipher: "aes-256-gcm",
          serializer: JSON,
          url_safe: true
        )
      end

      def validate_payload!(payload, branch_id:, status:)
        raise InvalidCursor unless payload.is_a?(Hash) && payload.keys.sort == PAYLOAD_KEYS
        raise InvalidCursor unless payload.fetch("version") == 1
        raise InvalidCursor unless payload.fetch("branch_id") == branch_id
        raise InvalidCursor unless payload.fetch("status") == status

        cursor = payload.fetch("cursor")
        raise InvalidCursor unless cursor.is_a?(Hash) && cursor.keys.sort == CURSOR_KEYS
      end
    end
  end
end
