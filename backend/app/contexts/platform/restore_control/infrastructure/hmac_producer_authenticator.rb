require "openssl"
require "digest"
require "json"
require "time"

module Platform
  module RestoreControl
    module Infrastructure
      class HmacProducerAuthenticator
        def initialize(secrets)
          @secrets = secrets.transform_keys(&:dup).transform_values(&:dup).freeze
        end

        def sign(content:, **attributes)
          secret = @secrets.fetch(attributes.fetch(:producer_identity))
          digest = attributes.fetch(:content_digest, Digest::SHA256.hexdigest(content))
          OpenSSL::HMAC.hexdigest("SHA256", secret, canonical_payload(**attributes, content_digest: digest))
        end

        def verify?(content:, provenance_signature:, **attributes)
          expected = sign(content:, **attributes)
          actual = provenance_signature
          expected.bytesize == actual.bytesize && OpenSSL.secure_compare(expected, actual)
        rescue KeyError
          false
        end

        private

        def canonical_payload(evidence_id:, evidence_type:, attempt_id:, invocation_id:, target_generation:,
          producer_identity:, collected_at:, content_digest:, requirement:, validation_outcome:, tool_metadata:, **)
          [
            "after-four.restore-evidence.v1", evidence_id, evidence_type, attempt_id, invocation_id,
            target_generation, producer_identity, collected_at.utc.iso8601(6), content_digest, requirement,
            validation_outcome,
            JSON.generate(tool_metadata.sort.to_h)
          ].join("\0")
        end
      end
    end
  end
end
