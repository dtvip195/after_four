module OrderingComposition
  Dependencies = Data.define(
    :order_repository,
    :payment_gateway,
    :quote_gateway,
    :receipt_repository,
    :repricing_acceptance_repository,
    :commercial_transition_boundary,
    :audit_log,
    :unit_of_work
  )

  module_function

  def dependencies
    Dependencies.new(
      order_repository: Orders::Infrastructure::Persistence::ActiveRecordOrderRepository.new,
      payment_gateway: Payments::Infrastructure::Adapters::OrderingPaymentGateway.new,
      quote_gateway: OrderingCatalogQuoteAdapter.new,
      receipt_repository: Orders::Infrastructure::Persistence::ActiveRecordOperationReceiptRepository.new,
      repricing_acceptance_repository: Orders::Infrastructure::Persistence::ActiveRecordRepricingAcceptanceRepository.new,
      commercial_transition_boundary: OrderingCommercialTransitionBoundaryAdapter.new,
      audit_log: OrderingAuditAdapter.new,
      unit_of_work: OrderingTransactionAdapter.new
    )
  end

  def create_draft_use_case(clock: -> { Time.current })
    current = dependencies
    Orders::Application::UseCases::CreateDraft.new(
      order_repository: current.order_repository,
      receipt_repository: current.receipt_repository,
      commercial_transition_boundary: current.commercial_transition_boundary,
      audit_log: current.audit_log,
      unit_of_work: current.unit_of_work,
      id_generator: -> { SecureRandom.uuid },
      order_number_token_generator: -> { SecureRandom.hex(6) },
      clock: clock
    )
  end

  def confirm_use_case(clock: -> { Time.current })
    current = dependencies
    Orders::Application::UseCases::Confirm.new(
      order_repository: current.order_repository,
      quote_gateway: current.quote_gateway,
      payment_gateway: current.payment_gateway,
      receipt_repository: current.receipt_repository,
      commercial_transition_boundary: current.commercial_transition_boundary,
      audit_log: current.audit_log,
      unit_of_work: OrderingTransactionAdapter.new(isolation: :repeatable_read),
      payment_window: Orders::Domain::ValueObjects::PaymentWindow.new(
        Rails.configuration.x.orders.payment_window_seconds
      ),
      clock: clock
    )
  end

  def add_item_use_case(clock: -> { Time.current })
    current = dependencies
    Orders::Application::UseCases::AddItem.new(
      order_repository: current.order_repository,
      quote_gateway: current.quote_gateway,
      receipt_repository: current.receipt_repository,
      commercial_transition_boundary: current.commercial_transition_boundary,
      audit_log: current.audit_log,
      unit_of_work: current.unit_of_work,
      id_generator: -> { SecureRandom.uuid },
      clock: clock
    )
  end

  def change_item_quantity_use_case(clock: -> { Time.current })
    current = dependencies
    Orders::Application::UseCases::ChangeItemQuantity.new(
      order_repository: current.order_repository,
      quote_gateway: current.quote_gateway,
      receipt_repository: current.receipt_repository,
      repricing_acceptance_repository: current.repricing_acceptance_repository,
      commercial_transition_boundary: current.commercial_transition_boundary,
      audit_log: current.audit_log,
      unit_of_work: current.unit_of_work,
      id_generator: -> { SecureRandom.uuid },
      clock: clock
    )
  end

  def remove_item_use_case(clock: -> { Time.current })
    current = dependencies
    Orders::Application::UseCases::RemoveItem.new(
      order_repository: current.order_repository,
      receipt_repository: current.receipt_repository,
      commercial_transition_boundary: current.commercial_transition_boundary,
      audit_log: current.audit_log,
      unit_of_work: current.unit_of_work,
      clock: clock
    )
  end

  def reprice_draft_use_case(clock: -> { Time.current })
    current = dependencies
    Orders::Application::UseCases::RepriceDraft.new(
      order_repository: current.order_repository,
      quote_gateway: current.quote_gateway,
      receipt_repository: current.receipt_repository,
      repricing_acceptance_repository: current.repricing_acceptance_repository,
      commercial_transition_boundary: current.commercial_transition_boundary,
      audit_log: current.audit_log,
      unit_of_work: current.unit_of_work,
      id_generator: -> { SecureRandom.uuid },
      clock: clock
    )
  end

  def change_table_reference_use_case(clock: -> { Time.current })
    current = dependencies
    Orders::Application::UseCases::ChangeTableReference.new(
      order_repository: current.order_repository,
      change_repository: Orders::Infrastructure::Persistence::ActiveRecordTableReferenceChangeRepository.new,
      unit_of_work: current.unit_of_work,
      id_generator: -> { SecureRandom.uuid },
      clock: clock
    )
  end

  def hold_use_case
    current = dependencies
    Orders::Application::UseCases::Hold.new(
      order_repository: current.order_repository,
      payment_gateway: current.payment_gateway,
      audit_log: current.audit_log,
      unit_of_work: current.unit_of_work
    )
  end

  def expire_pending_use_case
    current = dependencies
    Orders::Application::UseCases::ExpirePending.new(
      order_repository: current.order_repository,
      payment_gateway: current.payment_gateway,
      audit_log: current.audit_log,
      unit_of_work: current.unit_of_work
    )
  end

  def order_read_query
    Orders::Application::Queries::GetOrder.new(
      reader: Orders::Infrastructure::Persistence::ActiveRecordOrderReadModel.new
    )
  end

  def orders_read_query
    Orders::Application::Queries::ListOrders.new(
      reader: Orders::Infrastructure::Persistence::ActiveRecordOrderReadModel.new
    )
  end

  def customer_orders_read_query
    Orders::Application::Queries::ListCustomerOrders.new(
      reader: Orders::Infrastructure::Persistence::ActiveRecordOrderReadModel.new
    )
  end
end
