class AddOwnerInvitationTokenReissue < ActiveRecord::Migration[8.1]
  EMAIL_STATUS_CONSTRAINT = "platform_notification_email_status_allowed"

  def up
    add_column :owner_invitations, :token_generation, :integer, null: false, default: 1
    add_check_constraint :owner_invitations, "token_generation > 0",
      name: "owner_invitations_token_generation_positive"

    remove_check_constraint :platform_notification_email_deliveries,
      name: EMAIL_STATUS_CONSTRAINT
    add_check_constraint :platform_notification_email_deliveries, <<~SQL.squish,
      status IN (
        'pending', 'processing', 'retryable_failure', 'uncertain', 'submitted',
        'delivered', 'delayed', 'bounced', 'complained', 'suppressed',
        'permanent_failure', 'superseded'
      )
    SQL
      name: EMAIL_STATUS_CONSTRAINT
  end

  def down
    if connection.select_value("SELECT EXISTS (SELECT 1 FROM owner_invitations WHERE token_generation > 1)")
      raise ActiveRecord::IrreversibleMigration,
        "cannot remove invitation token generation after a token reissue"
    end
    if connection.select_value(<<~SQL.squish)
      SELECT EXISTS (
        SELECT 1 FROM platform_notification_email_deliveries WHERE status = 'superseded'
      )
    SQL
      raise ActiveRecord::IrreversibleMigration,
        "cannot remove superseded invitation delivery evidence"
    end

    remove_check_constraint :platform_notification_email_deliveries,
      name: EMAIL_STATUS_CONSTRAINT
    add_check_constraint :platform_notification_email_deliveries, <<~SQL.squish,
      status IN (
        'pending', 'processing', 'retryable_failure', 'uncertain', 'submitted',
        'delivered', 'delayed', 'bounced', 'complained', 'suppressed',
        'permanent_failure'
      )
    SQL
      name: EMAIL_STATUS_CONSTRAINT

    remove_check_constraint :owner_invitations,
      name: "owner_invitations_token_generation_positive"
    remove_column :owner_invitations, :token_generation
  end
end
