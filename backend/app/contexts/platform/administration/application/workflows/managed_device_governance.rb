require "digest"
require "securerandom"

module Platform
  module Administration
    module Application
      module Workflows
        class ManagedDeviceGovernance
          def initialize(store:, audit_trail:, transaction_boundary:)
            @store = store
            @audit_trail = audit_trail
            @transaction_boundary = transaction_boundary
          end

          def register(context:, identity:, label:, platform:)
            identity_text = required_text(identity, 255)
            normalized_label = required_text(label, 120)
            normalized_platform = required_platform(platform)
            record = transaction_boundary.call do
              result = store.register(
                identity_digest: Digest::SHA256.hexdigest(identity_text),
                label: normalized_label,
                platform: normalized_platform,
                actor_id: context.root_identity_id,
                session_id: context.session_id,
                now: Time.current
              )
              append_event!(context:, action: "platform.root.managed_device.registered",
                target_id: result.id, outcome: "requested",
                metadata: { "platform" => normalized_platform })
              result
            end
            serialize(record)
          end

          def approve(context:, id:, reason:)
            normalized_reason = required_text(reason, 500)
            record = transaction_boundary.call do
              result = store.approve(
                id:, actor_id: context.root_identity_id, session_id: context.session_id,
                reason: normalized_reason, now: Time.current
              )
              append_event!(context:, action: "platform.root.managed_device.approved",
                target_id: result.id, outcome: "approved",
                metadata: { "reason" => normalized_reason })
              result
            end
            serialize(record)
          end

          def revoke(context:, id:, reason:)
            normalized_reason = required_text(reason, 500)
            record = transaction_boundary.call do
              result = store.revoke(
                id:, actor_id: context.root_identity_id, session_id: context.session_id,
                reason: normalized_reason, now: Time.current
              )
              append_event!(context:, action: "platform.root.managed_device.revoked",
                target_id: result.id, outcome: "revoked",
                metadata: { "reason" => normalized_reason })
              result
            end
            serialize(record)
          end

          private

          attr_reader :store, :audit_trail, :transaction_boundary

          def required_text(value, maximum)
            text = value.to_s.strip
            raise Errors::InvalidInput if text.empty? || text.length > maximum

            text
          end

          def required_platform(value)
            platform = required_text(value, 32)
            return platform if %w[windows_server macos other_managed].include?(platform)

            raise Errors::InvalidInput
          end

          def append_event!(context:, action:, target_id:, outcome:, metadata:)
            audit_trail.append(attributes: {
              actor_type: "platform_root",
              actor_id: context.root_identity_id,
              session_id: context.session_id,
              action:, target_type: "platform_root_managed_device", target_id:, outcome:,
              correlation_id: SecureRandom.uuid,
              policy_version: "platform-root-managed-device-v1",
              metadata:, occurred_at: Time.current, recorded_at: Time.current
            })
          end

          def serialize(record)
            {
              id: record.id,
              identity_digest: record.identity_digest,
              label: record.label,
              platform: record.platform,
              status: record.status,
              registered_at: record.registered_at,
              approved_at: record.approved_at,
              revoked_at: record.revoked_at,
              registered_by_platform_root_identity_id: record.registered_by_platform_root_identity_id,
              approved_by_platform_root_identity_id: record.approved_by_platform_root_identity_id,
              approval_reason: record.approval_reason,
              revoked_by_platform_root_identity_id: record.revoked_by_platform_root_identity_id
            }
          end
        end
      end
    end
  end
end
