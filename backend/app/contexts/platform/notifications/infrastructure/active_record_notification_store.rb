require "securerandom"

module Platform
  module Notifications
    module Infrastructure
      class ActiveRecordNotificationStore
        include Application::Ports::NotificationStore

        NotificationRecord = Persistence::NotificationRecord
        EmailDeliveryRecord = Persistence::EmailDeliveryRecord
        DeliveryAttemptRecord = Persistence::DeliveryAttemptRecord
        ProviderEventRecord = Persistence::ProviderEventRecord
        SuppressionRecord = Persistence::SuppressionRecord
        CLAIMABLE_STATUSES = %w[pending retryable_failure uncertain].freeze
        TERMINAL_STATUSES = %w[delivered bounced complained suppressed permanent_failure superseded].freeze
        PROVIDER_EVENT_STATUSES = {
          "email.sent" => "submitted",
          "email.delivered" => "delivered",
          "email.delivery_delayed" => "delayed",
          "email.bounced" => "bounced",
          "email.complained" => "complained",
          "email.failed" => "permanent_failure"
        }.freeze
        STATUS_RANK = {
          "pending" => 0, "processing" => 1, "retryable_failure" => 1, "uncertain" => 1,
          "submitted" => 2, "delayed" => 3, "delivered" => 4,
          "bounced" => 5, "permanent_failure" => 5, "complained" => 6, "suppressed" => 6
        }.freeze
        LEASE_DURATION = 5.minutes

        def initialize(cipher: PayloadCipher.new, renderer: EmailRenderer.new,
          page_reader: Platform::Pagination::Infrastructure::ActiveRecordPageReader.new,
          provider: "resend")
          @cipher = cipher
          @renderer = renderer
          @page_reader = page_reader
          @provider = provider
        end

        def publish(intent:)
          rendered = intent.email_message ? renderer.render(intent:) : nil
          encrypted_email = intent.email_message ? cipher.encrypt(intent.recipient.email) : nil
          encrypted_payload = rendered ? cipher.encrypt(rendered) : nil
          notification = nil
          delivery = nil
          created = false

          NotificationRecord.transaction(requires_new: true) do
            notification = NotificationRecord.find_by(source_recipient_attributes(intent))
            unless notification
              notification = NotificationRecord.create!(notification_attributes(intent))
              created = true
            end
            if rendered
              delivery = EmailDeliveryRecord.find_or_create_by!(platform_notification_id: notification.id) do |record|
                record.assign_attributes(
                  provider:,
                  idempotency_key: "after-four-notification-#{notification.id}",
                  recipient_address_digest: cipher.address_digest(intent.recipient.email),
                  recipient_address_ciphertext: encrypted_email,
                  payload_ciphertext: encrypted_payload,
                  status: "pending",
                  available_at: intent.occurred_at
                )
              end
            end
          end
          Application::Contracts::PublishedNotification.new(
            notification_id: notification.id,
            delivery_id: delivery&.id,
            created:
          )
        rescue ActiveRecord::RecordNotUnique
          notification = NotificationRecord.find_by!(source_recipient_attributes(intent))
          Application::Contracts::PublishedNotification.new(
            notification_id: notification.id,
            delivery_id: notification.email_delivery&.id,
            created: false
          )
        rescue ActiveRecord::ActiveRecordError
          raise Application::Errors::DeliveryUnavailable
        end

        def inbox(recipient_kind:, recipient_reference:, page_request:)
          scope = NotificationRecord.where(recipient_kind:, recipient_reference:)
            .includes(:email_delivery).order(occurred_at: :desc, id: :desc)
          page = page_reader.call(relation: scope, request: page_request)
          Application::Contracts::InboxPage.new(
            notifications: page.items.map { |record| serialize_notification(record) },
            page: page.page,
            per_page: page.per_page,
            total_count: page.total_count,
            total_pages: page.total_pages,
            unread_count: NotificationRecord.where(
              recipient_kind:, recipient_reference:, read_at: nil
            ).count
          )
        rescue ActiveRecord::ActiveRecordError
          raise Application::Errors::DeliveryUnavailable
        end

        def mark_read(notification_id:, recipient_kind:, recipient_reference:, now:)
          record = NotificationRecord.find_by(
            id: notification_id,
            recipient_kind:,
            recipient_reference:
          )
          return unless record

          record.update!(read_at: now) unless record.read_at
          serialize_notification(record.reload)
        rescue ActiveRecord::ActiveRecordError
          raise Application::Errors::DeliveryUnavailable
        end

        def mark_all_read(recipient_kind:, recipient_reference:, now:)
          NotificationRecord.where(
            recipient_kind:,
            recipient_reference:,
            read_at: nil
          ).update_all(read_at: now, updated_at: now)
        rescue ActiveRecord::ActiveRecordError
          raise Application::Errors::DeliveryUnavailable
        end

        def due_delivery_ids(limit:, now:)
          EmailDeliveryRecord.where(
            "(status IN (?) AND available_at <= ?) OR " \
            "(status = 'processing' AND lease_expires_at <= ?)",
            CLAIMABLE_STATUSES, now, now
          ).order(:available_at, :id).limit(limit).pluck(:id)
        rescue ActiveRecord::ActiveRecordError
          raise Application::Errors::DeliveryUnavailable
        end

        def claim_delivery(delivery_id:, now:)
          claim = nil
          EmailDeliveryRecord.transaction do
            delivery = EmailDeliveryRecord.lock.find_by(id: delivery_id)
            break unless delivery && delivery_due?(delivery, now)
            attempt_number = delivery.attempt_count + 1
            if attempt_number > Application::DispatchEmailDelivery::MAXIMUM_ATTEMPTS
              delivery.update!(status: "permanent_failure", terminal_at: now,
                last_error_code: "attempt_limit", last_error_at: now,
                lease_token: nil, lease_expires_at: nil)
              break
            end

            lease_token = SecureRandom.uuid
            if suppressed?(delivery.recipient_address_digest)
              delivery.update!(status: "suppressed", attempt_count: attempt_number,
                terminal_at: now, last_error_code: "recipient_suppressed", last_error_at: now,
                lease_token: nil, lease_expires_at: nil)
              create_attempt!(delivery:, attempt_number:, lease_token:, now:,
                outcome: "suppressed", completed_at: now, error_code: "recipient_suppressed")
              break
            end

            recipient_email = cipher.decrypt(delivery.recipient_address_ciphertext)
            payload = cipher.decrypt(delivery.payload_ciphertext, json: true)
            delivery.update!(
              status: "processing",
              attempt_count: attempt_number,
              lease_token:,
              lease_expires_at: now + LEASE_DURATION
            )
            create_attempt!(delivery:, attempt_number:, lease_token:, now:)
            claim = Application::Contracts::DeliveryClaim.new(
              delivery_id: delivery.id,
              lease_token:,
              attempt_number:,
              idempotency_key: delivery.idempotency_key,
              recipient_email:,
              from_email: payload.fetch("from"),
              subject: payload.fetch("subject"),
              html: payload.fetch("html"),
              text: payload.fetch("text"),
              tags: payload.fetch("tags")
            )
          end
          claim
        rescue ActiveRecord::ActiveRecordError, KeyError
          raise Application::Errors::DeliveryUnavailable
        rescue Application::Errors::DeliveryUnavailable
          mark_payload_failure(delivery_id:, now:)
          nil
        end

        def record_submitted(claim:, receipt:, now:)
          EmailDeliveryRecord.transaction do
            delivery = locked_claim_delivery(claim)
            delivery.update!(
              status: "submitted",
              provider_message_id: receipt.provider_message_id,
              submitted_at: now,
              last_error_code: nil,
              last_error_at: nil,
              lease_token: nil,
              lease_expires_at: nil
            )
            finish_attempt!(delivery:, claim:, outcome: "submitted", now:,
              provider_message_id: receipt.provider_message_id)
          end
          true
        rescue ActiveRecord::ActiveRecordError
          raise Application::Errors::DeliveryUnavailable
        end

        def record_failure(claim:, classification:, error_code:, retry_at:, now:)
          outcome = classification.to_s
          raise Application::Errors::InvalidInput unless %w[
            retryable_failure uncertain permanent_failure
          ].include?(outcome)
          EmailDeliveryRecord.transaction do
            delivery = locked_claim_delivery(claim)
            terminal = outcome == "permanent_failure"
            delivery.update!(
              status: outcome,
              available_at: retry_at || delivery.available_at,
              terminal_at: terminal ? now : nil,
              last_error_code: error_code,
              last_error_at: now,
              lease_token: nil,
              lease_expires_at: nil
            )
            finish_attempt!(delivery:, claim:, outcome:, now:, error_code:)
          end
          true
        rescue ActiveRecord::ActiveRecordError
          raise Application::Errors::DeliveryUnavailable
        end

        def apply_provider_event(event:, now:)
          result = nil
          ProviderEventRecord.transaction do
            existing = ProviderEventRecord.find_by(
              provider: event.provider,
              provider_event_id: event.provider_event_id
            )
            if existing
              raise Application::Errors::InvalidWebhook unless existing.payload_digest == event.payload_digest
              result = :duplicate
              next
            end

            next_status = PROVIDER_EVENT_STATUSES[event.event_type]
            delivery = event.provider_message_id && EmailDeliveryRecord.lock.find_by(
              provider: event.provider,
              provider_message_id: event.provider_message_id
            )
            outcome = if next_status.nil?
              "ignored"
            elsif delivery.nil?
              "orphaned"
            else
              apply_delivery_status!(delivery:, status: next_status, event:, now:)
              "applied"
            end
            ProviderEventRecord.create!(
              provider: event.provider,
              provider_event_id: event.provider_event_id,
              provider_message_id: event.provider_message_id,
              event_type: event.event_type,
              payload_digest: event.payload_digest,
              outcome:,
              occurred_at: event.occurred_at,
              processed_at: now
            )
            result = outcome.to_sym
          end
          result
        rescue ActiveRecord::RecordNotUnique
          :duplicate
        rescue ActiveRecord::ActiveRecordError
          raise Application::Errors::DeliveryUnavailable
        end

        def operational_snapshot(now:)
          overdue_cutoff = now - 2.minutes
          due_scope = EmailDeliveryRecord.where(
            status: CLAIMABLE_STATUSES,
            available_at: ..overdue_cutoff
          )
          Application::Contracts::OperationalSnapshot.new(
            status_counts: EmailDeliveryRecord.group(:status).count.sort.to_h.freeze,
            overdue_delivery_count: due_scope.count,
            stale_lease_count: EmailDeliveryRecord.where(
              status: "processing",
              lease_expires_at: ..now
            ).count,
            orphaned_provider_event_count: ProviderEventRecord.where(
              outcome: "orphaned",
              processed_at: (now - 24.hours)..
            ).count,
            active_suppression_count: SuppressionRecord.where(cleared_at: nil).count,
            oldest_due_at: due_scope.minimum(:available_at),
            observed_at: now
          )
        rescue ActiveRecord::ActiveRecordError
          raise Application::Errors::DeliveryUnavailable
        end

        def published?(source_event_key:, recipient_kind: nil, recipient_reference: nil)
          scope = NotificationRecord.where(source_event_key:)
          scope = scope.where(recipient_kind:) if recipient_kind
          scope = scope.where(recipient_reference:) if recipient_reference
          scope.exists?
        rescue ActiveRecord::ActiveRecordError
          raise Application::Errors::DeliveryUnavailable
        end

        def supersede_pending_owner_invitation_delivery(event_reference:, now:)
          notification = NotificationRecord.lock.find_by(
            event_type: "owner.invitation.issued",
            metadata: { "event_reference" => event_reference.to_s }
          )
          return unless notification

          delivery = EmailDeliveryRecord.lock.find_by(platform_notification_id: notification.id)
          return unless delivery&.status == "pending" && delivery.attempt_count.zero? &&
            delivery.provider_message_id.nil? && delivery.submitted_at.nil?

          delivery.update!(status: "superseded", terminal_at: now, updated_at: now)
          delivery.id
        rescue ActiveRecord::ActiveRecordError
          raise Application::Errors::DeliveryUnavailable
        end

        private

        attr_reader :cipher, :renderer, :page_reader, :provider

        def source_recipient_attributes(intent)
          {
            source_event_key: intent.source_event_key,
            recipient_kind: intent.recipient.kind,
            recipient_reference: intent.recipient.reference
          }
        end

        def notification_attributes(intent)
          source_recipient_attributes(intent).merge(
            event_type: intent.event_type,
            category: intent.category,
            severity: intent.severity,
            title: intent.title,
            body: intent.body,
            action_path: intent.action_path,
            metadata: intent.metadata,
            occurred_at: intent.occurred_at
          )
        end

        def serialize_notification(record)
          {
            id: record.id,
            event_type: record.event_type,
            category: record.category,
            severity: record.severity,
            title: record.title,
            body: record.body,
            action_path: record.action_path,
            metadata: record.metadata,
            occurred_at: record.occurred_at,
            read_at: record.read_at,
            email_status: record.email_delivery&.status
          }
        end

        def delivery_due?(delivery, now)
          (CLAIMABLE_STATUSES.include?(delivery.status) && delivery.available_at <= now) ||
            (delivery.status == "processing" && delivery.lease_expires_at && delivery.lease_expires_at <= now)
        end

        def suppressed?(digest)
          SuppressionRecord.where(recipient_address_digest: digest, cleared_at: nil).exists?
        end

        def create_attempt!(delivery:, attempt_number:, lease_token:, now:, outcome: "started",
          completed_at: nil, error_code: nil)
          DeliveryAttemptRecord.create!(
            platform_notification_email_delivery_id: delivery.id,
            attempt_number:,
            lease_token:,
            outcome:,
            error_code:,
            started_at: now,
            completed_at:
          )
        end

        def locked_claim_delivery(claim)
          EmailDeliveryRecord.lock.find_by!(
            id: claim.delivery_id,
            status: "processing",
            lease_token: claim.lease_token,
            attempt_count: claim.attempt_number
          )
        end

        def finish_attempt!(delivery:, claim:, outcome:, now:, provider_message_id: nil, error_code: nil)
          DeliveryAttemptRecord.lock.find_by!(
            platform_notification_email_delivery_id: delivery.id,
            attempt_number: claim.attempt_number,
            lease_token: claim.lease_token,
            outcome: "started"
          ).update!(
            outcome:,
            provider_message_id:,
            error_code:,
            completed_at: now
          )
        end

        def mark_payload_failure(delivery_id:, now:)
          EmailDeliveryRecord.transaction do
            delivery = EmailDeliveryRecord.lock.find_by(id: delivery_id)
            return unless delivery && delivery_due?(delivery, now)

            attempt_number = delivery.attempt_count + 1
            if attempt_number > Application::DispatchEmailDelivery::MAXIMUM_ATTEMPTS
              delivery.update!(
                status: "permanent_failure",
                terminal_at: now,
                last_error_code: "attempt_limit",
                last_error_at: now,
                lease_token: nil,
                lease_expires_at: nil
              )
              return
            end
            lease_token = SecureRandom.uuid
            delivery.update!(
              status: "permanent_failure",
              attempt_count: attempt_number,
              terminal_at: now,
              last_error_code: "payload_decryption_failed",
              last_error_at: now,
              lease_token: nil,
              lease_expires_at: nil
            )
            create_attempt!(delivery:, attempt_number:, lease_token:, now:,
              outcome: "permanent_failure", completed_at: now,
              error_code: "payload_decryption_failed")
          end
        end

        def apply_delivery_status!(delivery:, status:, event:, now:)
          return if STATUS_RANK.fetch(status) < STATUS_RANK.fetch(delivery.status)

          attributes = { status: }
          attributes[:delivered_at] = event.occurred_at if status == "delivered"
          attributes[:terminal_at] = now if TERMINAL_STATUSES.include?(status)
          delivery.update!(attributes)
          create_suppression!(delivery:, status:, event:, now:) if %w[bounced complained].include?(status)
        end

        def create_suppression!(delivery:, status:, event:, now:)
          SuppressionRecord.create!(
            recipient_address_digest: delivery.recipient_address_digest,
            reason: status == "complained" ? "complaint" : "bounce",
            provider: event.provider,
            provider_message_id: event.provider_message_id,
            active_at: now
          )
        rescue ActiveRecord::RecordNotUnique
          nil
        end
      end
    end
  end
end
