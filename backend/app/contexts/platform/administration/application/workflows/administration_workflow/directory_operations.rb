module Platform::Administration::Application::Workflows::AdministrationWorkflow::DirectoryOperations
  Error = Platform::Administration::Application::Errors

  def overview(context:)
    directory_counts = directory.counts
    identity_counts = identity_gateway.platform_counts(brand_ids: directory.all_brand_ids)
    {
      counts: {
        brands: directory_counts.fetch(:brands),
        branches: directory_counts.fetch(:branches),
        active_owners: identity_counts.fetch(:active_owners),
        active_root_sessions: identity_gateway.active_root_session_count(now: Time.current),
        open_support_requests: support_access.open_count
      },
      recent_events: serialize_events(audit_trail.recent(limit: 10)),
      root_identity_id: context.root_identity_id
    }
  end

  def list_brands(context:, query: nil, status: nil)
    { brands: directory.list_brands(query:, status:, limit: 200).map(&:to_h) }
  end

  def show_brand(context:, id:)
    brand = find_brand(id)
    assignments = target_directory.assignments_for_brand(brand_id: brand.id)
    {
      brand: brand.to_h,
      owner_assignments: assignments.map do |assignment|
        serialize_owner_assignment(assignment).merge(
          owner: serialize_owner_identity(assignment.owner)
        )
      end,
      available_owners: target_directory.available_owners.map do |owner|
        serialize_owner_identity(owner)
      end
    }
  end

  def create_brand(context:, name:, slug:)
    brand = transaction_boundary.call do
      record = target_directory.create_brand(
        name: required_text(name, 200),
        slug: normalized_slug(slug)
      )
      brand_role_provisioner.call(
        brand_id: record.id,
        created_by_platform_root_identity_id: context.root_identity_id
      )
      append_event!(
        context:,
        action: "platform.brand.created",
        target_type: "brand",
        target_id: record.id,
        metadata: { hierarchy: "brand_direct" }
      )
      record
    end
    { brand: directory.find_brand(id: brand.id).to_h }
  end

  def update_brand(context:, id:, name: nil, slug: nil)
    brand = transaction_boundary.call do
      current = find_brand(id, lock: true)
      attributes = {}
      attributes[:name] = required_text(name, 200) if name
      attributes[:slug] = normalized_slug(slug) if slug
      raise Error::InvalidInput if attributes.empty?

      record = directory.update_brand(id: current.id, **attributes)
      append_event!(context:, action: "platform.brand.updated", target_type: "brand",
        target_id: record.id, metadata: { fields: attributes.keys })
      record
    end
    { brand: brand.to_h }
  end

  def transition_brand(context:, id:, status:)
    brand = transaction_boundary.call do
      current = find_brand(id, lock: true)
      record = directory.transition_brand(id: current.id, status:)
      append_event!(context:, action: "platform.brand.status_changed", target_type: "brand",
        target_id: record.id, metadata: { status: record.status })
      record
    end
    { brand: brand.to_h }
  end

  def list_owners(context:, brand_id: nil)
    owners = target_directory.owners(brand_id: brand_id.presence, limit: 300)
    {
      owners: owners.map do |owner|
        serialize_owner_identity(owner).merge(
          assignment: owner.assignment && serialize_owner_assignment(owner.assignment)
        )
      end
    }
  end

  def create_owner(context:, owner_id:, owner_name:, email:, password:, password_confirmation:)
    owner = transaction_boundary.call do
      record = target_directory.create_owner(
        owner_code: required_owner_code(owner_id),
        display_name: required_text(owner_name, 120),
        email: required_email(email),
        password: required_password(password, password_confirmation)
      )
      append_event!(context:, action: "platform.owner.created", target_type: "owner_identity",
        target_id: record.id, metadata: { owner_code: record.owner_code })
      record
    end
    { owner: serialize_owner_identity(owner) }
  end

  def update_owner_identity(context:, id:, display_name: nil, status: nil)
    owner = transaction_boundary.call do
      record = identity_gateway.owner_identity(id:, lock: true) || raise(Error::NotFound)
      attributes = {}
      attributes[:display_name] = required_text(display_name, 120) if display_name.present?
      if status.present?
        raise Error::InvalidInput unless %w[active suspended revoked].include?(status)
        if status == "revoked" && identity_gateway.owner_has_active_assignment?(
          owner_identity_id: record.id
        )
          raise Error::Conflict
        end
        raise Error::Conflict if record.status == "revoked" && status != "revoked"

        attributes[:status] = status
        attributes[:suspended_at] = status == "suspended" ? Time.current : nil
        attributes[:revoked_at] = Time.current if status == "revoked"
      end
      raise Error::InvalidInput if attributes.empty?

      updated = identity_gateway.update_owner_identity(id: record.id, attributes:)
      if %w[suspended revoked].include?(status)
        identity_gateway.revoke_owner_access(
          id: updated.id, reason: "owner_identity_#{status}", now: Time.current
        )
      end
      append_event!(context:, action: "platform.owner.identity_updated",
        target_type: "owner_identity", target_id: updated.id,
        metadata: { status: updated.status, display_name_changed: display_name.present? })
      updated
    end
    { owner: serialize_owner_identity(owner) }
  end

  def list_accounts(context:, status: nil)
    owners = target_directory.owners(limit: 300)
    owners = owners.select { |owner| owner.status == status } if status.present?
    workforce = identity_gateway.workforce_users(
      brand_ids: directory.all_brand_ids,
      status: status.presence,
      limit: 500
    )
    {
      owner_identities: owners.map { |owner| serialize_owner_identity(owner) },
      workforce_identities: workforce.map { |user| serialize_workforce_identity(user) }
    }
  end

  private

  def find_brand(id, lock: false)
    directory.find_brand(id:, lock:) || raise(Error::NotFound)
  end

  def required_owner_code(value)
    code = required_text(value, 100)
    raise Error::InvalidInput unless code.match?(/\A[A-Za-z0-9][A-Za-z0-9._-]{2,99}\z/)

    code
  end

  def required_password(password, confirmation)
    normalized = password.to_s.unicode_normalize(:nfc)
    raise Error::InvalidInput unless normalized == confirmation.to_s.unicode_normalize(:nfc)
    raise Error::InvalidInput unless normalized.length.between?(12, 128)

    normalized
  end

  def normalized_slug(value)
    slug = required_text(value, 100).downcase
    raise Error::InvalidInput unless slug.match?(/\A[a-z0-9](?:[a-z0-9-]{0,98}[a-z0-9])?\z/)

    slug
  end

  def required_email(value)
    email = required_text(value, 254).downcase
    raise Error::InvalidInput unless URI::MailTo::EMAIL_REGEXP.match?(email)

    email
  end

  def serialize_owner_identity(owner)
    owner_code = owner.owner_code if owner.respond_to?(:owner_code)
    {
      id: owner.id,
      owner_id: owner_code || owner.id,
      email: owner.email,
      display_name: owner.display_name,
      status: owner.status,
      activated_at: owner.activated_at,
      suspended_at: owner.suspended_at,
      revoked_at: owner.revoked_at
    }
  end

  def serialize_owner_assignment(assignment)
    {
      id: assignment.id,
      owner_identity_id: assignment.owner_identity_id,
      brand_id: assignment.brand_id,
      status: assignment.status,
      assigned_at: assignment.assigned_at,
      suspended_at: assignment.suspended_at,
      ended_at: assignment.ended_at
    }
  end

  def serialize_workforce_identity(user)
    {
      id: user.id,
      brand_id: user.brand_id,
      username: user.username,
      email: user.email,
      status: user.status,
      memberships: user.memberships.map do |membership|
        {
          id: membership.id,
          brand_id: membership.brand_id,
          branch_id: membership.branch_id,
          permission_profile_revision_id: membership.permission_profile_revision_id,
          permission_profile_name: membership.permission_profile_name,
          permission_profile_version: membership.permission_profile_version,
          status: membership.status,
          assigned_at: membership.assigned_at,
          ended_at: membership.ended_at
        }
      end
    }
  end
end
