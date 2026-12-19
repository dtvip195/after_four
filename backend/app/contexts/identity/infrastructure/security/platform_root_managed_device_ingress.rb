require "digest"
require "openssl"
require "ipaddr"

module Identity
  module Infrastructure
    module Security
      class PlatformRootManagedDeviceIngress
        DeviceContext = Data.define(:id, :label, :platform)
        HEADER_DEVICE = "HTTP_X_AFTER_FOUR_DEVICE_ID"
        HEADER_TIMESTAMP = "HTTP_X_AFTER_FOUR_DEVICE_TIMESTAMP"
        HEADER_NONCE = "HTTP_X_AFTER_FOUR_DEVICE_NONCE"
        HEADER_PROOF = "HTTP_X_AFTER_FOUR_DEVICE_PROOF"
        HEADER_PLANE = "HTTP_X_AFTER_FOUR_INGRESS_PLANE"
        MAXIMUM_CLOCK_SKEW = 60
        DEVICE_PATTERN = /\A[!-~]{16,255}\z/
        NONCE_PATTERN = /\A[A-Za-z0-9_-]{22,128}\z/
        PROOF_PATTERN = /\A[0-9a-f]{64}\z/

        def initialize(
          signing_key: Rails.configuration.x.platform_auth.device_ingress_signing_key,
          private_proxy_networks: Rails.configuration.x.platform_auth.private_proxy_networks,
          enforced: Rails.configuration.x.platform_auth.managed_device_enforced,
          clock: -> { Time.current },
          device_record: Persistence::PlatformRootManagedDeviceRecord,
          proof_record: Persistence::PlatformRootDeviceProofRecord
        )
          @signing_key = signing_key
          @private_proxy_networks = private_proxy_networks
          @enforced = enforced
          @clock = clock
          @device_record = device_record
          @proof_record = proof_record
        end

        def enforced? = @enforced

        def verify(request)
          return unless enforced?
          return unless private_ingress?(request)
          device_identity = request.env[HEADER_DEVICE].to_s
          timestamp_text = request.env[HEADER_TIMESTAMP].to_s
          nonce = request.env[HEADER_NONCE].to_s
          proof = request.env[HEADER_PROOF].to_s.downcase
          return unless device_identity.match?(DEVICE_PATTERN) && nonce.match?(NONCE_PATTERN) &&
            proof.match?(PROOF_PATTERN)
          timestamp = Integer(timestamp_text, 10)
          issued_at = Time.at(timestamp).utc
          current_time = @clock.call
          return if issued_at > current_time
          return if (current_time.to_i - timestamp).abs > MAXIMUM_CLOCK_SKEW

          expected = OpenSSL::HMAC.hexdigest(
            "SHA256", @signing_key,
            canonical_request(request, device_identity, timestamp_text, nonce)
          )
          return unless ActiveSupport::SecurityUtils.secure_compare(expected, proof)

          device = @device_record.find_by(
            identity_digest: Digest::SHA256.hexdigest(device_identity), status: "active"
          )
          return unless device && device.approved_at && device.revoked_at.nil? &&
            device.registered_by_platform_root_identity_id.present? &&
            device.approved_by_platform_root_identity_id.present? &&
            device.approval_reason.to_s.strip.present?

          fingerprint = Digest::SHA256.hexdigest(
            [ request.request_method.upcase, request.path, device.id, timestamp_text, nonce ].join("\n")
          )
          @proof_record.create!(
            platform_root_managed_device_id: device.id,
            nonce_digest: Digest::SHA256.hexdigest(nonce),
            request_fingerprint: fingerprint,
            issued_at: issued_at,
            consumed_at: current_time,
            expires_at: issued_at + MAXIMUM_CLOCK_SKEW,
            created_at: current_time,
            updated_at: current_time
          )
          DeviceContext.new(id: device.id.to_s, label: device.label, platform: device.platform).freeze
        rescue ArgumentError, ActiveRecord::RecordNotUnique, ActiveRecord::RecordInvalid,
          IPAddr::InvalidAddressError, KeyError
          nil
        end

        def self.proof(signing_key:, method:, path:, device_identity:, timestamp:, nonce:)
          OpenSSL::HMAC.hexdigest(
            "SHA256", signing_key,
            [ "after-four-root-device-v1", method.to_s.upcase, path, device_identity,
              timestamp.to_s, nonce ].join("\n")
          )
        end

        private

        def private_ingress?(request)
          return false unless request.env[HEADER_PLANE] == "private-root"
          immediate_peer = IPAddr.new(request.env.fetch("REMOTE_ADDR"))
          @private_proxy_networks.any? { |network| network.include?(immediate_peer) }
        end

        def canonical_request(request, device_identity, timestamp, nonce)
          [ "after-four-root-device-v1", request.request_method.upcase, request.path,
            device_identity, timestamp, nonce ].join("\n")
        end
      end
    end
  end
end
