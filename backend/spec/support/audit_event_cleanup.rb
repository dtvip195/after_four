module AuditEventCleanup
  def immutable_authority_truncate_guards
    [
      %w[legacy_business_action_assurances legacy_business_action_assurances_immutable],
      %w[legacy_business_authentication_events legacy_business_authentication_events_immutable],
      %w[legacy_business_webauthn_accounts legacy_business_webauthn_accounts_immutable],
      %w[legacy_business_webauthn_ceremonies legacy_business_webauthn_ceremonies_immutable],
      %w[legacy_business_webauthn_credentials legacy_business_webauthn_credentials_immutable],
      %w[legacy_role_assignments legacy_role_assignments_immutable],
      %w[legacy_role_assignments role_assignments_reject_truncate],
      %w[legacy_session_mfa_assurances legacy_session_mfa_assurances_immutable],
      %w[legacy_session_mfa_assurances session_mfa_assurances_reject_truncate],
      %w[owner_assignment_history brand_owner_memberships_reject_truncate],
      %w[owner_assignment_decisions owner_membership_decisions_reject_truncate],
      %w[owner_assignment_proposals owner_membership_proposals_reject_truncate]
    ]
  end

  def delete_audit_events_as_database_owner(relation)
    connection = ActiveRecord::Base.connection
    connection.execute("ALTER TABLE audit_events DISABLE TRIGGER audit_events_append_only")
    relation.delete_all
  ensure
    connection&.execute("ALTER TABLE audit_events ENABLE TRIGGER audit_events_append_only")
  end


  def delete_brand_audit_events_as_database_owner(relation)
    connection = ActiveRecord::Base.connection
    connection.execute(
      "ALTER TABLE brand_audit_events DISABLE TRIGGER brand_audit_events_reject_update_delete"
    )
    relation.delete_all
  ensure
    connection&.execute(
      "ALTER TABLE brand_audit_events ENABLE TRIGGER brand_audit_events_reject_update_delete"
    )
  end
end
