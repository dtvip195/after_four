class CreatePlatformNotifications < ActiveRecord::Migration[8.1]
  def change
    create_table :platform_notifications, id: :uuid do |t|
      t.string :recipient_kind, null: false, limit: 32
      t.string :recipient_reference, null: false, limit: 160
      t.string :source_event_key, null: false, limit: 200
      t.string :event_type, null: false, limit: 160
      t.string :category, null: false, limit: 64
      t.string :severity, null: false, limit: 16
      t.string :title, null: false, limit: 200
      t.text :body, null: false
      t.string :action_path, limit: 500
      t.jsonb :metadata, null: false, default: {}
      t.datetime :occurred_at, null: false
      t.datetime :read_at
      t.timestamps
    end
    add_index :platform_notifications,
      [ :source_event_key, :recipient_kind, :recipient_reference ],
      unique: true,
      name: "uq_platform_notifications_source_recipient"
    add_index :platform_notifications,
      [ :recipient_kind, :recipient_reference, :occurred_at, :id ],
      order: { occurred_at: :desc, id: :desc },
      name: "ix_platform_notifications_inbox"
    add_index :platform_notifications,
      [ :recipient_kind, :recipient_reference, :occurred_at ],
      where: "read_at IS NULL",
      name: "ix_platform_notifications_unread"
    add_check_constraint :platform_notifications,
      "recipient_kind IN ('platform_root', 'owner', 'workforce', 'workforce_invitee')",
      name: "platform_notification_recipient_kind_allowed"
    add_check_constraint :platform_notifications,
      "severity IN ('info', 'important', 'critical')",
      name: "platform_notification_severity_allowed"
    add_check_constraint :platform_notifications,
      "char_length(body) BETWEEN 1 AND 4000",
      name: "platform_notification_body_bounded"
    add_check_constraint :platform_notifications,
      "action_path IS NULL OR (action_path LIKE '/%' AND action_path NOT LIKE '%?%')",
      name: "platform_notification_action_path_safe"

    create_table :platform_notification_email_deliveries, id: :uuid do |t|
      t.references :platform_notification, type: :uuid, null: false,
        foreign_key: { on_delete: :restrict }, index: false
      t.string :provider, null: false, limit: 32
      t.string :idempotency_key, null: false, limit: 100
      t.string :recipient_address_digest, null: false, limit: 64
      t.text :recipient_address_ciphertext, null: false
      t.text :payload_ciphertext, null: false
      t.string :status, null: false, limit: 32, default: "pending"
      t.integer :attempt_count, null: false, default: 0
      t.datetime :available_at, null: false
      t.uuid :lease_token
      t.datetime :lease_expires_at
      t.string :provider_message_id, limit: 160
      t.string :last_error_code, limit: 80
      t.datetime :last_error_at
      t.datetime :submitted_at
      t.datetime :delivered_at
      t.datetime :terminal_at
      t.timestamps
    end
    add_index :platform_notification_email_deliveries, :platform_notification_id,
      unique: true, name: "uq_platform_notification_email_delivery"
    add_index :platform_notification_email_deliveries, :idempotency_key,
      unique: true, name: "uq_platform_notification_email_idempotency"
    add_index :platform_notification_email_deliveries,
      [ :status, :available_at, :id ],
      name: "ix_platform_notification_email_due"
    add_index :platform_notification_email_deliveries, :provider_message_id,
      where: "provider_message_id IS NOT NULL",
      name: "ix_platform_notification_email_provider_message"
    add_check_constraint :platform_notification_email_deliveries,
      "recipient_address_digest ~ '^[0-9a-f]{64}$'",
      name: "platform_notification_email_recipient_digest_format"
    add_check_constraint :platform_notification_email_deliveries,
      "status IN ('pending', 'processing', 'retryable_failure', 'uncertain', " \
      "'submitted', 'delivered', 'delayed', 'bounced', 'complained', " \
      "'suppressed', 'permanent_failure')",
      name: "platform_notification_email_status_allowed"
    add_check_constraint :platform_notification_email_deliveries,
      "attempt_count BETWEEN 0 AND 10",
      name: "platform_notification_email_attempt_count_bounded"
    add_check_constraint :platform_notification_email_deliveries,
      "(lease_token IS NULL) = (lease_expires_at IS NULL)",
      name: "platform_notification_email_lease_pair"
    add_check_constraint :platform_notification_email_deliveries,
      "(status = 'processing') = (lease_token IS NOT NULL)",
      name: "platform_notification_email_processing_lease"

    create_table :platform_notification_delivery_attempts, id: :uuid do |t|
      t.references :platform_notification_email_delivery, type: :uuid, null: false,
        foreign_key: { on_delete: :restrict }, index: false
      t.integer :attempt_number, null: false
      t.uuid :lease_token, null: false
      t.string :outcome, null: false, limit: 32, default: "started"
      t.string :provider_message_id, limit: 160
      t.string :error_code, limit: 80
      t.datetime :started_at, null: false
      t.datetime :completed_at
      t.timestamps
    end
    add_index :platform_notification_delivery_attempts,
      [ :platform_notification_email_delivery_id, :attempt_number ],
      unique: true,
      name: "uq_platform_notification_delivery_attempt"
    add_check_constraint :platform_notification_delivery_attempts,
      "attempt_number BETWEEN 1 AND 10",
      name: "platform_notification_attempt_number_bounded"
    add_check_constraint :platform_notification_delivery_attempts,
      "outcome IN ('started', 'submitted', 'retryable_failure', 'uncertain', " \
      "'permanent_failure', 'suppressed')",
      name: "platform_notification_attempt_outcome_allowed"

    create_table :platform_notification_provider_events, id: :uuid do |t|
      t.string :provider, null: false, limit: 32
      t.string :provider_event_id, null: false, limit: 200
      t.string :provider_message_id, limit: 160
      t.string :event_type, null: false, limit: 100
      t.string :payload_digest, null: false, limit: 64
      t.string :outcome, null: false, limit: 24
      t.datetime :occurred_at, null: false
      t.datetime :processed_at, null: false
      t.timestamps
    end
    add_index :platform_notification_provider_events,
      [ :provider, :provider_event_id ],
      unique: true,
      name: "uq_platform_notification_provider_event"
    add_index :platform_notification_provider_events,
      [ :provider_message_id, :occurred_at ],
      name: "ix_platform_notification_provider_message_event"
    add_check_constraint :platform_notification_provider_events,
      "payload_digest ~ '^[0-9a-f]{64}$'",
      name: "platform_notification_provider_payload_digest_format"
    add_check_constraint :platform_notification_provider_events,
      "outcome IN ('applied', 'ignored', 'orphaned')",
      name: "platform_notification_provider_event_outcome_allowed"

    create_table :platform_notification_suppressions, id: :uuid do |t|
      t.string :recipient_address_digest, null: false, limit: 64
      t.string :reason, null: false, limit: 32
      t.string :provider, null: false, limit: 32
      t.string :provider_message_id, limit: 160
      t.datetime :active_at, null: false
      t.datetime :cleared_at
      t.string :clearance_reason, limit: 500
      t.timestamps
    end
    add_index :platform_notification_suppressions, :recipient_address_digest,
      unique: true,
      where: "cleared_at IS NULL",
      name: "uq_platform_notification_active_suppression"
    add_check_constraint :platform_notification_suppressions,
      "recipient_address_digest ~ '^[0-9a-f]{64}$'",
      name: "platform_notification_suppression_digest_format"
    add_check_constraint :platform_notification_suppressions,
      "reason IN ('bounce', 'complaint', 'manual')",
      name: "platform_notification_suppression_reason_allowed"
  end
end
