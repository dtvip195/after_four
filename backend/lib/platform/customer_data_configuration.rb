require "base64"
require "digest"

module Platform
  module CustomerDataConfiguration
    Keyring = Data.define(:encryption_key, :digest_key)

    module_function

    def load
      if Rails.env.production?
        Keyring.new(
          encryption_key: decode_key!(ENV.fetch("CUSTOMER_DATA_ENCRYPTION_KEY_BASE64")),
          digest_key: ENV.fetch("CUSTOMER_DATA_DIGEST_KEY")
        )
      else
        Keyring.new(
          encryption_key: Rails.application.key_generator.generate_key(
            "after-four/customer-profile/encryption/v1", 32
          ),
          digest_key: Rails.application.key_generator.generate_key(
            "after-four/customer-profile/digest/v1", 64
          ).unpack1("H*")
        )
      end
    end

    def decode_key!(value)
      key = Base64.strict_decode64(value)
      raise "CUSTOMER_DATA_ENCRYPTION_KEY_BASE64 must decode to 32 bytes" unless key.bytesize == 32
      key
    rescue ArgumentError
      raise "CUSTOMER_DATA_ENCRYPTION_KEY_BASE64 must be strict Base64"
    end
    private_class_method :decode_key!
  end
end
