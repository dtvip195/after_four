module PreparationComposition
  Dependencies = Data.define(
    :order_gateway,
    :payment_gateway,
    :dispatch_repository,
    :outbox,
    :audit_log,
    :unit_of_work
  )

  module_function

  def dependencies
    Dependencies.new(
      order_gateway: Orders::Infrastructure::Adapters::PreparationOrderDispatchGateway.new,
      payment_gateway: Payments::Infrastructure::Adapters::PreparationPaymentSettlementGateway.new,
      dispatch_repository: Preparation::Infrastructure::Persistence::ActiveRecordDispatchRepository.new,
      outbox: Preparation::Infrastructure::Adapters::ActiveRecordOutbox.new,
      audit_log: Preparation::Infrastructure::Adapters::ActiveRecordAuditLog.new,
      unit_of_work: Preparation::Infrastructure::Persistence::ActiveRecordUnitOfWork.new
    )
  end

  def request_dispatch_use_case(clock: -> { Time.current })
    current = dependencies
    Preparation::Application::UseCases::RequestDispatch.new(
      order_gateway: current.order_gateway,
      payment_gateway: current.payment_gateway,
      dispatch_repository: current.dispatch_repository,
      outbox: current.outbox,
      audit_log: current.audit_log,
      unit_of_work: current.unit_of_work,
      id_generator: -> { SecureRandom.uuid },
      clock: clock
    )
  end

  def retry_dispatch_use_case
    current = dependencies
    Preparation::Application::UseCases::RetryDispatch.new(
      dispatch_repository: current.dispatch_repository,
      outbox: current.outbox,
      audit_log: current.audit_log,
      unit_of_work: current.unit_of_work
    )
  end

  def request_dispatch(order_id:, actor_id:, idempotency_key:, clock: -> { Time.current })
    request_dispatch_use_case(clock: clock).call(
      order_id: order_id,
      actor_id: actor_id,
      idempotency_key: idempotency_key
    )
  end

  def retry_dispatch(preparation_dispatch_id:, actor_id:, idempotency_key:, now: Time.current)
    retry_dispatch_use_case.call(
      preparation_dispatch_id: preparation_dispatch_id,
      actor_id: actor_id,
      idempotency_key: idempotency_key,
      now: now
    )
  end

  def settlement_dispatch_gateway
    Preparation::Infrastructure::Adapters::ActiveRecordSettlementDispatchGateway.new
  end

  def accept_dispatch_use_case(clock: -> { Time.current })
    Preparation::Application::UseCases::AcceptDispatch.new(
      order_snapshot_source: PreparationOrdersSnapshotSource.new,
      dispatch_repository: Preparation::Infrastructure::Persistence::ActiveRecordDispatchRepository.new,
      ticket_repository: Preparation::Infrastructure::Persistence::ActiveRecordPreparationTicketRepository.new,
      attempt_repository: Preparation::Infrastructure::Persistence::ActiveRecordDispatchAttemptRepository.new,
      outbox: Preparation::Infrastructure::Adapters::ActiveRecordDispatchOutboxConsumer.new,
      audit_log: PreparationTicketAuditAdapter.new,
      unit_of_work: PreparationTransactionAdapter.new,
      id_generator: -> { SecureRandom.uuid },
      clock: clock,
      failure_reference_source: -> { SecureRandom.uuid },
      recovery_policy: Preparation::Application::DispatchRecoveryPolicy.new,
      transition_boundary: Preparation::Infrastructure::Persistence::PostgresqlTransitionBoundary.new
    )
  end

  def accept_dispatch(outbox_event_id:, attempt_id:, lease_token:, clock: -> { Time.current })
    accept_dispatch_use_case(clock: clock).call(
      outbox_event_id: outbox_event_id,
      attempt_id: attempt_id,
      lease_token: lease_token
    )
  end

  def schedule_dispatch_intake_use_case(clock: -> { Time.current })
    Preparation::Application::UseCases::ScheduleDispatchIntake.new(
      attempt_repository: Preparation::Infrastructure::Persistence::ActiveRecordDispatchAttemptRepository.new,
      policy: Preparation::Application::DispatchRecoveryPolicy.new,
      token_source: -> { SecureRandom.uuid },
      worker_identity: "preparation.dispatch_consumer",
      failure_reference_source: -> { SecureRandom.uuid },
      clock: clock
    )
  end

  def heartbeat_dispatch_attempt(attempt_id:, lease_token:, clock: -> { Time.current })
    now = clock.call
    Preparation::Infrastructure::Persistence::ActiveRecordDispatchAttemptRepository.new.heartbeat(
      attempt_id: attempt_id,
      lease_token: lease_token,
      lease_expires_at: Preparation::Application::DispatchRecoveryPolicy.new.lease_expires_at(now: now),
      now: now
    )
  end

  def preparation_status_query
    Preparation::Application::Queries::GetPreparationStatus.new(
      order_scope_resolver: PreparationOrdersOrderScopeResolver.new(
        order_query: OrderingComposition.order_read_query
      ),
      reader: Preparation::Infrastructure::Persistence::ActiveRecordPreparationStatusReader.new
    )
  end

  def preparation_ticket_reader
    Preparation::Infrastructure::Persistence::ActiveRecordPreparationTicketReadModel.new
  end

  def preparation_tickets_query
    Preparation::Application::Queries::ListPreparationTickets.new(reader: preparation_ticket_reader)
  end

  def preparation_ticket_query
    Preparation::Application::Queries::GetPreparationTicket.new(reader: preparation_ticket_reader)
  end

  def dispatch_readiness_query(clock: -> { Time.current })
    Preparation::Application::Queries::InspectDispatchReadiness.new(
      reader: Preparation::Infrastructure::Adapters::ActiveRecordDispatchRecoveryReader.new,
      order_snapshot_source: PreparationOrdersSnapshotSource.new,
      clock: clock
    )
  end

  def preparation_execution_dependencies
    {
      ticket_repository: Preparation::Infrastructure::Persistence::ActiveRecordPreparationTicketRepository.new,
      receipt_repository: Preparation::Infrastructure::Persistence::ActiveRecordExecutionReceiptRepository.new,
      audit_log: PreparationExecutionAuditAdapter.new,
      unit_of_work: PreparationExecutionTransactionAdapter.new,
      transition_boundary: Preparation::Infrastructure::Persistence::PostgresqlTransitionBoundary.new
    }
  end

  def start_preparation_item_use_case(clock: -> { Time.current })
    Preparation::Application::UseCases::StartPreparationItem.new(
      **preparation_execution_dependencies,
      clock: clock
    )
  end

  def complete_preparation_item_use_case(clock: -> { Time.current })
    Preparation::Application::UseCases::CompletePreparationItem.new(
      **preparation_execution_dependencies,
      clock: clock
    )
  end

  def complete_preparation_ticket_use_case(clock: -> { Time.current })
    Preparation::Application::UseCases::CompletePreparationTicket.new(
      **preparation_execution_dependencies,
      clock: clock
    )
  end
end
