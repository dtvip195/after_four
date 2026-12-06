require "digest"
require "json"
require "openssl"

module Platform
  module Notifications
    module Infrastructure
      class PayloadCipher
        PURPOSE = "platform-notification-email-v1"

        def initialize(configuration: Platform::NotificationEmailConfiguration.new)
          @configuration = configuration
          @keyring = configuration.encryption_keys
          @current_key_id = configuration.current_key_id
        end

        def encrypt(value)
          serialized = value.is_a?(String) ? value : JSON.generate(value)
          encrypted = encryptor(current_key_id).encrypt_and_sign(serialized, purpose: PURPOSE)
          "#{current_key_id}:#{encrypted}"
        end

        def decrypt(value, json: false)
          key_id, encrypted = String(value).split(":", 2)
          raise Application::Errors::DeliveryUnavailable unless key_id && encrypted && keyring.key?(key_id)

          plaintext = encryptor(key_id).decrypt_and_verify(encrypted, purpose: PURPOSE)
          json ? JSON.parse(plaintext) : plaintext
        rescue ActiveSupport::MessageEncryptor::InvalidMessage, JSON::ParserError, ArgumentError
          raise Application::Errors::DeliveryUnavailable
        end

        def address_digest(email)
          OpenSSL::HMAC.hexdigest("SHA256", configuration.digest_key, String(email).strip.downcase)
        end

        private

        attr_reader :configuration, :keyring, :current_key_id

        def encryptor(key_id)
          ActiveSupport::MessageEncryptor.new(
            keyring.fetch(key_id),
            cipher: "aes-256-gcm",
            serializer: JSON
          )
        end
      end
    end
  end
end
