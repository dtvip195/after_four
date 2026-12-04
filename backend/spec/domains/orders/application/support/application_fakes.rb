require_relative "../../../../../app/contexts/orders/domain/errors/rule_violation"
require_relative "../../../../../app/contexts/orders/domain/value_objects/order_id"
require_relative "../../../../../app/contexts/orders/domain/value_objects/order_number"
require_relative "../../../../../app/contexts/orders/domain/value_objects/money"
require_relative "../../../../../app/contexts/orders/domain/value_objects/order_total"
require_relative "../../../../../app/contexts/orders/domain/value_objects/accepted_commercial_terms"
require_relative "../../../../../app/contexts/orders/domain/entities/order_item"
require_relative "../../../../../app/contexts/orders/domain/value_objects/service_channel"
require_relative "../../../../../app/contexts/orders/domain/value_objects/payment_window"
require_relative "../../../../../app/contexts/orders/domain/aggregates/order"
require_relative "../../../../../app/contexts/orders/application/errors/invalid_draft"
require_relative "../../../../../app/contexts/orders/application/input_validation"
require_relative "../../../../../app/contexts/orders/application/ports/audit_log"
require_relative "../../../../../app/contexts/orders/application/ports/order_repository"
require_relative "../../../../../app/contexts/orders/application/ports/payment_gateway"
require_relative "../../../../../app/contexts/orders/application/ports/unit_of_work"
require_relative "../../../../../app/contexts/orders/application/contracts/command_authorization"
require_relative "../../../../../app/contexts/orders/application/ports/commercial_quote_gateway"
require_relative "../../../../../app/contexts/orders/application/ports/operation_receipt_repository"
require_relative "../../../../../app/contexts/orders/application/ports/repricing_acceptance_repository"
require_relative "../../../../../app/contexts/orders/application/ports/commercial_transition_boundary"
require_relative "../../../../../app/contexts/orders/application/use_cases/create_draft"
require_relative "../../../../../app/contexts/orders/application/use_cases/confirm"
require_relative "../../../../../app/contexts/orders/application/use_cases/hold"
require_relative "../../../../../app/contexts/orders/application/use_cases/expire_pending"
require_relative "../../../../../app/contexts/orders/application/use_cases/add_item"
require_relative "../../../../../app/contexts/orders/application/commercial_quote_support"
require_relative "../../../../../app/contexts/orders/application/use_cases/change_item_quantity"
require_relative "../../../../../app/contexts/orders/application/use_cases/remove_item"
require_relative "../../../../../app/contexts/orders/application/use_cases/reprice_draft"

module OrderingApplicationSpecSupport
  NOW = Time.utc(2026, 11, 14, 10, 0, 0)
  ACTOR_ID = "e75b9410-c367-490b-bb05-fd0bd86a54ba"
  BRANCH_ID = "d4a98431-609d-4b50-92f5-c973aec268db"
  ORDER_ID = "0d13889c-916c-43e7-8f25-f21e19b6ef71"

  def draft_attributes
    {
      actor_id: ACTOR_ID,
      branch_id: BRANCH_ID,
      channel: "takeaway",
      currency_code: "VND",
      idempotency_key: "create-1",
      now: NOW
    }
  end

  def draft_order(id: ORDER_ID, branch_id: BRANCH_ID, key: "create-1")
    order = Orders::Domain::Aggregates::Order.draft(
      id: id,
      branch_id: branch_id,
      created_by_actor_id: ACTOR_ID,
      order_number: "AF-TEST",
      channel: "takeaway",
      total: Orders::Domain::ValueObjects::OrderTotal.new(amount: 0, currency_code: "VND"),
      creation_idempotency_key: key,
      creation_request_fingerprint: "a" * 64,
      created_at: NOW
    )
    quote = OrderingApplicationSpecSupport.accepted_quote_result(at: NOW).quote
    order.add_item(
      id: "2e7d54a0-9a21-4bec-978f-032df0eb8bb9",
      terms: Orders::Application::CommercialQuoteSupport.terms_for(quote, accepted_at: NOW),
      quantity: 2,
      note: nil,
      expected_version: 0,
      now: NOW
    )
    order
  end

  def confirmed_order(id: ORDER_ID)
    order = draft_order(id: id)
    order.confirm(
      idempotency_key: "confirm-#{id}",
      expected_version: order.lock_version,
      now: NOW,
      payment_window: Orders::Domain::ValueObjects::PaymentWindow.new(300)
    )
    order
  end

  class InMemoryOrderRepository
    include Orders::Application::Ports::OrderRepository
    attr_accessor :before_lock_return, :candidates, :sequence
    attr_reader :additions, :saves

    def initialize
      @orders = {}
      @additions = []
      @saves = []
      @candidates = []
    end

    def seed(order)
      @orders[order.id.to_s] = order
    end

    def find_by_creation_key(branch_id:, idempotency_key:)
      @orders.values.find do |order|
        order.branch_id == branch_id && order.creation_idempotency_key == idempotency_key
      end
    end

    def add(order)
      seed(order)
      additions << order
    end

    def lock(order_id)
      sequence&.push(:order_lock)
      before_lock_return&.call
      @orders.fetch(order_id)
    end

    def save(order)
      seed(order)
      saves << order
    end

    def expiration_candidate_ids(now:)
      candidates
    end
  end

  class PaymentGatewayFake
    include Orders::Application::Ports::PaymentGateway
    Snapshot = Data.define(:reference_id, :funding_status) do
      def unpaid?
        funding_status == "unpaid"
      end
    end

    attr_accessor :sequence
    attr_reader :created_targets, :statuses

    def initialize
      @created_targets = []
      @statuses = Hash.new("unpaid")
    end

    def create_target(order_id:, amount:, currency_code:, now:)
      created_targets << [ order_id, amount, currency_code, now ]
      "payment-1"
    end

    alias_method :create_or_lock_target, :create_target

    def reference_for_order(order_id:)
      "payment-1"
    end

    def lock_snapshot(order_id:)
      sequence&.push(:payment_lock)
      Snapshot.new(reference_id: "payment-1", funding_status: statuses[order_id])
    end
  end

  class AuditLogFake
    include Orders::Application::Ports::AuditLog
    Receipt = Data.define(:event_id)
    attr_reader :events

    def initialize
      @events = []
    end

    def order_created(transaction:, order:, authorization:, now:)
      events << [ :created, { transaction:, order:, authorization:, now: } ]
      Receipt.new(event_id: SecureRandom.uuid)
    end

    def order_confirmed(transaction:, order:, authorization:, before_state:, now:)
      events << [ :confirmed, { transaction:, order:, authorization:, before_state:, now: } ]
      Receipt.new(event_id: SecureRandom.uuid)
    end

    def order_item_added(transaction:, order:, item:, authorization:, idempotency_key:, now:)
      events << [ :item_added, {
        transaction: transaction,
        order: order,
        item: item,
        authorization: authorization,
        idempotency_key: idempotency_key,
        now: now
      } ]
      Receipt.new(event_id: SecureRandom.uuid)
    end

    def order_item_quantity_changed(
      transaction:, order:, item:, authorization:, idempotency_key:, before_state:, now:
    )
      events << [ :item_quantity_changed, {
        transaction:, order:, item:, authorization:, idempotency_key:, before_state:, now:
      } ]
      Receipt.new(event_id: SecureRandom.uuid)
    end

    def order_item_removed(transaction:, order:, item:, authorization:, idempotency_key:, now:)
      events << [ :item_removed, { transaction:, order:, item:, authorization:, idempotency_key:, now: } ]
      Receipt.new(event_id: SecureRandom.uuid)
    end

    def order_draft_repriced(transaction:, order:, acceptances:, authorization:, idempotency_key:, now:)
      events << [ :draft_repriced, { transaction:, order:, acceptances:, authorization:, idempotency_key:, now: } ]
      Receipt.new(event_id: SecureRandom.uuid)
    end

    def order_held(order:, actor_id:, reason:, now:)
      events << [ :held, { order: order, actor_id: actor_id, reason: reason, now: now } ]
    end

    def order_expired(order:, now:)
      events << [ :expired, { order: order, now: now } ]
    end
  end

  class CommercialQuoteGatewayFake
    include Orders::Application::Ports::CommercialQuoteGateway
    attr_accessor :result
    attr_reader :calls

    def initialize
      @calls = []
    end

    def quote(**arguments)
      calls << arguments
      result
    end
  end

  class OperationReceiptRepositoryFake
    include Orders::Application::Ports::OperationReceiptRepository
    attr_reader :receipts

    def initialize
      @receipts = []
    end

    def find(order_id:, operation_type:, idempotency_key:)
      receipts.find do |receipt|
        receipt.order_id == order_id && receipt.operation_type == operation_type &&
          receipt.idempotency_key == idempotency_key
      end
    end

    def add(receipt)
      stored = receipt.with(id: receipt.id || SecureRandom.uuid)
      receipts << stored
      stored
    end
  end

  class RepricingAcceptanceRepositoryFake
    include Orders::Application::Ports::RepricingAcceptanceRepository
    attr_reader :acceptances

    def initialize
      @acceptances = []
    end

    def next_sequence_for(order_item_id:)
      acceptances.count { |acceptance| acceptance.order_item_id == order_item_id } + 1
    end

    def append_all(values)
      acceptances.concat(values)
    end
  end

  class CommercialTransitionBoundaryFake
    include Orders::Application::Ports::CommercialTransitionBoundary

    def open(**)
      nil
    end

    def evidence(**)
      []
    end

    def complete(**)
      nil
    end
  end

  def self.accepted_quote_result(at: NOW)
    Orders::Application::Ports::CommercialQuoteGateway::Result.found(
      Orders::Application::Ports::CommercialQuoteGateway::Quote.new(
        branch_id: BRANCH_ID,
        category_id: "3e7d54a0-9a21-4bec-978f-032df0eb8bb9",
        category_name: "Coffee",
        product_id: "4e7d54a0-9a21-4bec-978f-032df0eb8bb9",
        product_name: "Cold Brew",
        variant_id: "5e7d54a0-9a21-4bec-978f-032df0eb8bb9",
        variant_name: "Regular",
        modifier_snapshot: [],
        price_version_id: "6e7d54a0-9a21-4bec-978f-032df0eb8bb9",
        publication_decision_reference: "7e7d54a0-9a21-4bec-978f-032df0eb8bb9",
        unit_price_amount: 40_000,
        currency_code: "VND",
        menu_revision: 1,
        evaluated_at: at,
        evidence_fingerprint: "c" * 64,
        accepted: true
      )
    )
  end

  class UnitOfWorkFake
    include Orders::Application::Ports::UnitOfWork
    attr_reader :calls

    def initialize
      @calls = 0
    end

    def call(&block)
      @calls += 1
      block.call
    end
  end
end
