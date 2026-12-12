module Platform
  module Notifications
    module Application
      module Ports
        module NotificationStore
          def publish(intent:)
            raise NotImplementedError
          end

          def inbox(recipient_kind:, recipient_reference:, page_request:)
            raise NotImplementedError
          end

          def mark_read(notification_id:, recipient_kind:, recipient_reference:, now:)
            raise NotImplementedError
          end

          def mark_all_read(recipient_kind:, recipient_reference:, now:)
            raise NotImplementedError
          end

          def due_delivery_ids(limit:, now:)
            raise NotImplementedError
          end

          def claim_delivery(delivery_id:, now:)
            raise NotImplementedError
          end

          def record_submitted(claim:, receipt:, now:)
            raise NotImplementedError
          end

          def record_failure(claim:, classification:, error_code:, retry_at:, now:)
            raise NotImplementedError
          end

          def apply_provider_event(event:, now:)
            raise NotImplementedError
          end

          def operational_snapshot(now:)
            raise NotImplementedError
          end

          def published?(source_event_key:, recipient_kind: nil, recipient_reference: nil)
            raise NotImplementedError
          end

          def supersede_pending_owner_invitation_delivery(event_reference:, now:)
            raise NotImplementedError
          end
        end
      end
    end
  end
end
