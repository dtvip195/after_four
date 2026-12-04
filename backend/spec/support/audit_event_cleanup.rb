module AuditEventCleanup
  def delete_audit_events_as_database_owner(relation)
    connection = ActiveRecord::Base.connection
    connection.execute("ALTER TABLE audit_events DISABLE TRIGGER audit_events_append_only")
    relation.delete_all
  ensure
    connection&.execute("ALTER TABLE audit_events ENABLE TRIGGER audit_events_append_only")
  end


  def delete_organization_audit_events_as_database_owner(relation)
    connection = ActiveRecord::Base.connection
    connection.execute(
      "ALTER TABLE organization_audit_events DISABLE TRIGGER organization_audit_events_reject_update_delete"
    )
    relation.delete_all
  ensure
    connection&.execute(
      "ALTER TABLE organization_audit_events ENABLE TRIGGER organization_audit_events_reject_update_delete"
    )
  end
end
