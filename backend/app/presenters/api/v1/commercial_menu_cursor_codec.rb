module Api
  module V1
    class CommercialMenuCursorCodec
      class InvalidCursor < StandardError; end

      PURPOSE = "pos-branch-commercial-menu-v1".freeze
      PAYLOAD_KEYS = %w[branch_id cursor version].freeze
      CURSOR_KEYS = %w[assortment_id position].freeze

      def initialize(encryptor: default_encryptor)
        @encryptor = encryptor
      end

      def encode(cursor:, branch_id:)
        return unless cursor
        unless cursor.instance_of?(Catalog::Application::Contracts::BranchCommercialMenuCursor)
          raise InvalidCursor
        end

        encryptor.encrypt_and_sign(
          {
            "version" => 1,
            "branch_id" => branch_id,
            "cursor" => {
              "position" => cursor.position,
              "assortment_id" => cursor.assortment_id
            }
          },
          purpose: PURPOSE
        )
      rescue ActiveSupport::MessageEncryptor::InvalidMessage, ArgumentError, TypeError
        raise InvalidCursor
      end

      def decode(token:, branch_id:)
        raise InvalidCursor unless token.is_a?(String) && token.present?

        payload = encryptor.decrypt_and_verify(token, purpose: PURPOSE)
        validate_payload!(payload, branch_id:)
        Catalog::Application::Contracts::BranchCommercialMenuCursor.new(
          position: payload.fetch("cursor").fetch("position"),
          assortment_id: payload.fetch("cursor").fetch("assortment_id")
        )
      rescue ActiveSupport::MessageEncryptor::InvalidMessage, KeyError, ArgumentError, TypeError
        raise InvalidCursor
      end

      private

      attr_reader :encryptor

      def default_encryptor
        key_length = ActiveSupport::MessageEncryptor.key_len("aes-256-gcm")
        key = Rails.application.key_generator.generate_key("pos-branch-commercial-menu-cursor", key_length)
        ActiveSupport::MessageEncryptor.new(
          key,
          cipher: "aes-256-gcm",
          serializer: JSON,
          url_safe: true
        )
      end

      def validate_payload!(payload, branch_id:)
        raise InvalidCursor unless payload.is_a?(Hash) && payload.keys.sort == PAYLOAD_KEYS
        raise InvalidCursor unless payload.fetch("version") == 1
        raise InvalidCursor unless payload.fetch("branch_id") == branch_id

        cursor = payload.fetch("cursor")
        raise InvalidCursor unless cursor.is_a?(Hash) && cursor.keys.sort == CURSOR_KEYS
      end
    end
  end
end
