require "digest"

module Identity
  module Infrastructure
    module Security
      module SecretVerifier
        private

        def split_cookie(value)
          session_id, secret, extra = value.to_s.split(".", 3)
          return [ nil, nil ] if extra || secret.to_s.empty?
          return [ nil, nil ] unless Application::Contracts::SafeFailureReference.valid_value?(session_id)

          [ session_id, secret ]
        end

        def secure_digest_match?(expected_digest, raw_value)
          return false unless expected_digest.to_s.match?(/\A[0-9a-f]{64}\z/)
          return false if raw_value.to_s.empty?

          ActiveSupport::SecurityUtils.secure_compare(expected_digest, digest(raw_value))
        end

        def digest(value)
          Digest::SHA256.hexdigest(value.to_s)
        end
      end
    end
  end
end
