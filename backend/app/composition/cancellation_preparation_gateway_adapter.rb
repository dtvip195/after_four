class CancellationPreparationGatewayAdapter
  Snapshot = Orders::Application::Ports::CancellationPreparationGateway::Snapshot

  def snapshot(organization_id:, branch_id:, order_id:, lock: false)
    scope = Preparation::Infrastructure::Persistence::PreparationTicketRecord.where(
      organization_id: organization_id, branch_id: branch_id, order_id: order_id
    )
    ticket = lock ? scope.lock.first : scope.first
    return Snapshot.new(state: "none", ticket_id: nil, item_count: 0) unless ticket

    items = ticket.preparation_item_records
    items = items.lock if lock
    records = items.to_a
    state = if records.all? { |item| item.status == "queued" }
      "queued"
    elsif records.all? { |item| item.status == "completed" }
      "completed"
    else
      "in_progress"
    end
    Snapshot.new(state: state, ticket_id: ticket.id.to_s, item_count: records.length)
  end

  def apply(case_snapshot:, authorization:, now:)
    order_id = case_snapshot.fetch(:order_id)
    Preparation::Infrastructure::Persistence::CancellationFenceRecord.find_or_create_by!(
      order_id: order_id
    ) do |fence|
      fence.id = SecureRandom.uuid
      fence.organization_id = authorization.organization_id
      fence.branch_id = authorization.branch_id
      fence.order_cancellation_case_id = case_snapshot.fetch(:id)
      fence.fenced_at = now
      fence.created_at = now
    end
    ticket = Preparation::Infrastructure::Persistence::PreparationTicketRecord.lock.find_by(
      organization_id: authorization.organization_id,
      branch_id: authorization.branch_id,
      order_id: order_id
    )
    return unless ticket
    ticket.preparation_item_records.lock.each do |item|
      consequence = case item.status
      when "queued" then "queued_cancelled"
      when "in_progress" then "waste"
      when "completed" then "customer_exception"
      end
      Preparation::Infrastructure::Persistence::CancellationConsequenceRecord.find_or_create_by!(
        order_cancellation_case_id: case_snapshot.fetch(:id),
        preparation_item_id: item.id
      ) do |record|
        record.id = SecureRandom.uuid
        record.organization_id = authorization.organization_id
        record.branch_id = authorization.branch_id
        record.order_id = order_id
        record.preparation_ticket_id = ticket.id
        record.consequence_type = consequence
        record.source_status = item.status
        record.recorded_by_actor_id = authorization.actor_id
        record.recorded_at = now
        record.created_at = now
      end
    end
  end

  def blockers(case_id:)
    statuses = Preparation::Infrastructure::Persistence::RemakeRecord.where(
      order_cancellation_case_id: case_id
    ).pluck(:status)
    statuses.any? { |status| %w[requested approved queued].include?(status) } ? [ "remake_outstanding" ] : []
  end
end
