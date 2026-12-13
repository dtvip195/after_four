require "base64"
require "json"
require "openssl"

module Payments
  module Infrastructure
    module Adapters
      class BankTransferBeneficiarySecurity
        include Application::Ports::BeneficiaryConfigurationProtection

        class InvalidConfiguration < Application::Ports::BeneficiaryConfigurationProtection::InvalidConfiguration; end

        CIPHER = "aes-256-gcm".freeze
        KEY_BYTES = 32
        MAXIMUM_QR_BYTES = 512

        def initialize(encoded_key: ENV["AFTER_FOUR_BANK_BENEFICIARY_ENCRYPTION_KEY"])
          @encoded_key = encoded_key
        end

        def encrypt(value, purpose:)
          encryptor.encrypt_and_sign(required_text(value), purpose: required_purpose(purpose))
        rescue ActiveSupport::MessageEncryptor::InvalidMessage, ArgumentError, TypeError
          raise InvalidConfiguration, "bank beneficiary encryption failed"
        end

        def decrypt(ciphertext, purpose:)
          value = encryptor.decrypt_and_verify(
            required_text(ciphertext),
            purpose: required_purpose(purpose)
          )
          required_text(value)
        rescue ActiveSupport::MessageEncryptor::InvalidMessage, ArgumentError, TypeError
          raise InvalidConfiguration, "bank beneficiary decryption failed"
        end

        def digest(value, purpose:)
          OpenSSL::HMAC.hexdigest("SHA256", key, "#{required_purpose(purpose)}\0#{required_text(value)}")
        end

        def protect(plan:)
          Application::Ports::BeneficiaryConfigurationProtection::ProtectedValues.new(
            account_number_ciphertext: encrypt(
              plan.account_number, purpose: "account:#{plan.configuration_id}"
            ),
            account_number_digest: digest(
              plan.account_number, purpose: "account:#{plan.branch_id}"
            ),
            account_number_last4: plan.account_number.delete(" -").last(4),
            qr_payload_ciphertext: plan.qr_payload && encrypt(
              plan.qr_payload, purpose: "qr:#{plan.configuration_id}"
            ),
            qr_payload_digest: plan.qr_payload && digest(
              plan.qr_payload, purpose: "qr:#{plan.branch_id}"
            ),
            configuration_digest: digest(
              plan.canonical_payload,
              purpose: "configuration:#{plan.branch_id}:#{plan.version}"
            )
          )
        end

        def validate_qr_payload!(value)
          qr_policy.validate_qr_payload!(value)
        rescue Domain::Errors::RuleViolation => error
          raise InvalidConfiguration, error.message
        end

        def crc16(value)
          qr_policy.crc16(value)
        end

        private

        attr_reader :encoded_key

        def key
          @key ||= decode_key(encoded_key)
        end

        def encryptor
          @encryptor ||= ActiveSupport::MessageEncryptor.new(key, cipher: CIPHER, serializer: JSON)
        end

        def decode_key(encoded_key)
          decoded = Base64.strict_decode64(encoded_key.to_s)
          raise InvalidConfiguration, "bank beneficiary encryption key must contain 32 bytes" unless
            decoded.bytesize == KEY_BYTES

          decoded.freeze
        rescue ArgumentError
          raise InvalidConfiguration, "bank beneficiary encryption key is invalid"
        end

        def required_text(value)
          raise InvalidConfiguration, "bank beneficiary value is invalid" unless
            value.is_a?(String) && value.present?

          value
        end

        def required_purpose(value)
          purpose = required_text(value)
          raise InvalidConfiguration, "bank beneficiary purpose is invalid" unless
            purpose.match?(/\A[a-z][a-z0-9:_-]{2,160}\z/)

          purpose
        end

        def qr_policy
          @qr_policy ||= Domain::Policies::BankBeneficiaryConfigurationPolicy.new
        end
      end
    end
  end
end
