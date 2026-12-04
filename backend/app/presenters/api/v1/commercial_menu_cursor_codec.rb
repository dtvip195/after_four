module Api
  module V1
    class CommercialMenuCursorCodec
      class InvalidCursor < StandardError; end

      PURPOSE = "pos-branch-commercial-menu-v2".freeze
      PAYLOAD_KEYS = %w[branch_id cursor organization_id version].freeze
      CURSOR_KEYS = %w[assortment_digest assortment_id menu_lock_version position publication_revision publication_status].freeze

      def initialize(encryptor: default_encryptor)
        @encryptor = encryptor
      end

      def encode(cursor:, organization_id:, branch_id:)
        return unless cursor
        unless cursor.instance_of?(Catalog::Application::Contracts::BranchCommercialMenuCursor)
          raise InvalidCursor
        end

        encryptor.encrypt_and_sign(
          {
            "version" => 2,
            "organization_id" => organization_id,
            "branch_id" => branch_id,
            "cursor" => {
              "publication_revision" => cursor.publication_revision,
              "publication_status" => cursor.publication_status,
              "menu_lock_version" => cursor.menu_lock_version,
              "assortment_digest" => cursor.assortment_digest,
              "position" => cursor.position,
              "assortment_id" => cursor.assortment_id
            }
          },
          purpose: PURPOSE
        )
      rescue ActiveSupport::MessageEncryptor::InvalidMessage, ArgumentError, TypeError
        raise InvalidCursor
      end

      def decode(token:, organization_id:, branch_id:)
        raise InvalidCursor unless token.is_a?(String) && token.present?

        payload = encryptor.decrypt_and_verify(token, purpose: PURPOSE)
        validate_payload!(payload, organization_id:, branch_id:)
        Catalog::Application::Contracts::BranchCommercialMenuCursor.new(
          organization_id: payload.fetch("organization_id"),
          branch_id: payload.fetch("branch_id"),
          publication_revision: payload.fetch("cursor").fetch("publication_revision"),
          publication_status: payload.fetch("cursor").fetch("publication_status"),
          menu_lock_version: payload.fetch("cursor").fetch("menu_lock_version"),
          assortment_digest: payload.fetch("cursor").fetch("assortment_digest"),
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

      def validate_payload!(payload, organization_id:, branch_id:)
        raise InvalidCursor unless payload.is_a?(Hash) && payload.keys.sort == PAYLOAD_KEYS
        raise InvalidCursor unless payload.fetch("version") == 2
        raise InvalidCursor unless payload.fetch("organization_id") == organization_id
        raise InvalidCursor unless payload.fetch("branch_id") == branch_id

        cursor = payload.fetch("cursor")
        raise InvalidCursor unless cursor.is_a?(Hash) && cursor.keys.sort == CURSOR_KEYS
      end
    end
  end
end
