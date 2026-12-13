require "digest"
require "json"
require "openssl"

module Customers
  module Infrastructure
    class DataProtection
      PURPOSE = "after-four-customer-profile-v1"

      def initialize(keyring: Platform::CustomerDataConfiguration.load)
        @encryptor = ActiveSupport::MessageEncryptor.new(
          keyring.encryption_key,
          cipher: "aes-256-gcm",
          serializer: JSON
        )
        @digest_key = keyring.digest_key
      end

      def encrypt(attributes)
        encryptor.encrypt_and_sign(attributes, purpose: PURPOSE)
      end

      def decrypt(ciphertext)
        value = encryptor.decrypt_and_verify(ciphertext, purpose: PURPOSE)
        raise ActiveSupport::MessageEncryptor::InvalidMessage unless value.is_a?(Hash)
        value
      end

      def digest(value)
        OpenSSL::HMAC.hexdigest("SHA256", digest_key, value.to_s)
      end

      private

      attr_reader :encryptor, :digest_key
    end
  end
end
