module Platform::Administration::Application::Workflows::AdministrationWorkflow::SupportAccessOperations
  Error = Platform::Administration::Application::Errors

  def list_support_grants(context:, brand_id: nil, status: nil)
    expire_support_grants!
    { grants: support_access.list(brand_id:, status:, limit: 200).map { |grant| serialize_support_grant(grant) } }
  end

  def request_support_access(context:, brand_id:, business_justification:, scope: {}, duration_minutes: 60)
    grant = transaction_boundary.call do
      brand = find_brand(brand_id, lock: true)
      duration = Integer(duration_minutes)
      raise Error::InvalidInput unless duration.between?(15, 240)

      start_time = Time.current
      record = support_access.create(attributes: {
        brand_id: brand.id,
        requested_by_root_id: context.root_identity_id,
        status: "requested",
        business_justification: required_text(business_justification, 2_000),
        scope: scope.is_a?(Hash) ? scope : raise(Error::InvalidInput),
        read_only: true,
        starts_at: start_time,
        expires_at: start_time + duration.minutes
      })
      event = append_event!(context:, action: "platform.support.access_requested",
        target_type: "platform_support_access_grant", target_id: record.id,
        outcome: "requested", metadata: { brand_id: brand.id, expires_at: record.expires_at.iso8601 })
      notify_active_brand_owners!(
        brand_id: brand.id,
        event:,
        title: I18n.t("notifications.success.support_requested_title"),
        body: I18n.t("notifications.success.support_requested_body", expires_at: record.expires_at.utc.iso8601)
      )
      record
    end
    { grant: serialize_support_grant(grant) }
  end

  def activate_support_access(context:, id:)
    grant = transaction_boundary.call do
      record = support_access.activate(id:, now: Time.current) || raise(Error::NotFound)
      append_event!(context:, action: "platform.support.access_activated",
        target_type: "platform_support_access_grant", target_id: record.id,
        outcome: "approved", metadata: { brand_id: record.brand_id })
      record
    end
    { grant: serialize_support_grant(grant) }
  end

  def revoke_support_access(context:, id:, reason:)
    grant = transaction_boundary.call do
      record = support_access.revoke(
        id:, reason: required_text(reason, 160), now: Time.current
      ) || raise(Error::Conflict)
      append_event!(context:, action: "platform.support.access_revoked",
        target_type: "platform_support_access_grant", target_id: record.id,
        outcome: "revoked", metadata: { brand_id: record.brand_id })
      record
    end
    { grant: serialize_support_grant(grant) }
  end

  private

  def notify_active_brand_owners!(brand_id:, event:, title:, body:)
    identity_gateway.active_owner_recipients(brand_id:).each do |owner|
      notification_publisher.owner_administration_event(
        owner:,
        source_event_key: "platform-event:#{event.id}",
        event_type: event.action,
        title:,
        body:,
        event_reference: event.target_id,
        occurred_at: event.occurred_at,
        severity: "critical",
        action_path: "/owner/administration/support"
      )
    end
  end

  def expire_support_grants! = support_access.expire(now: Time.current)

  def serialize_support_grant(grant)
    {
      id: grant.id,
      brand_id: grant.brand_id,
      requested_by_root_id: grant.requested_by_root_id,
      status: grant.status,
      business_justification: grant.business_justification,
      scope: grant.scope,
      read_only: grant.read_only,
      starts_at: grant.starts_at,
      expires_at: grant.expires_at,
      activated_at: grant.activated_at,
      revoked_at: grant.revoked_at,
      revocation_reason: grant.revocation_reason
    }
  end
end
