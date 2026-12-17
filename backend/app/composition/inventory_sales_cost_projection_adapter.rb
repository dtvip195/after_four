require "bigdecimal"

class InventorySalesCostProjectionAdapter < Inventory::Application::Ports::SalesCostProjection
  def initialize(order_read_model:, payment_status_reader:, refund_read_model:,
    read_scope_factory: OrderingInternalOrderReadScopeAdapter.new)
    @order_read_model = order_read_model
    @payment_status_reader = payment_status_reader
    @refund_read_model = refund_read_model
    @read_scope_factory = read_scope_factory
  end

  def report(branch_id:, consumption_facts:, as_of:, current:)
    return empty_report if consumption_facts.empty?

    facts = canonical_facts(consumption_facts)
    orders = load_orders(branch_id, facts)
    payments = load_payments(facts)
    refund_totals = load_refunds(branch_id, facts, as_of)
    build_report(facts, orders, payments, refund_totals, as_of, current)
  rescue ArgumentError, KeyError, TypeError
    missing_report("Sales, payment or refund evidence is incomplete or inconsistent")
  end

  private

  attr_reader :order_read_model, :payment_status_reader, :refund_read_model, :read_scope_factory

  def canonical_facts(facts)
    facts.map do |fact|
      {
        source_order_id: fact.fetch(:source_order_id).to_s,
        source_order_item_id: fact.fetch(:source_order_item_id).to_s,
        catalog_variant_id: fact.fetch(:catalog_variant_id).to_s,
        sold_quantity: Integer(fact.fetch(:sold_quantity)),
        recognized_at: fact.fetch(:recognized_at).to_time.utc
      }.freeze
    end
  end

  def load_orders(branch_id, facts)
    branch = Orders::Application::Contracts::BranchReference.new(branch_id)
    facts.map { |fact| fact.fetch(:source_order_id) }.uniq.to_h do |order_id|
      result = order_read_model.find(
        branch_reference: branch,
        order_reference: Orders::Application::Contracts::OrderReference.new(order_id),
        read_scope: read_scope_factory.call(branch_id:)
      )
      raise ArgumentError unless result.found?

      [ order_id, result.fact ]
    end
  end

  def load_payments(facts)
    facts.map { |fact| fact.fetch(:source_order_id) }.uniq.to_h do |order_id|
      result = payment_status_reader.find(
        order_reference: Payments::Application::Contracts::OrderReference.new(order_id)
      )
      raise ArgumentError unless result.found?

      [ order_id, result.fact ]
    end
  end

  def load_refunds(branch_id, facts, as_of)
    order_references = facts.map { |fact| fact.fetch(:source_order_id) }.uniq.map do |order_id|
      Payments::Application::Contracts::OrderReference.new(order_id)
    end
    result = refund_read_model.succeeded_totals(
      branch_reference: Payments::Application::Contracts::BranchReference.new(branch_id),
      order_references: order_references,
      before: as_of
    )
    raise ArgumentError unless result.found?

    result.facts.to_h { |fact| [ fact.order_id.to_s, fact ] }
  end

  def build_report(facts, orders, payments, refund_totals, as_of, current)
    selected = distinct_items(facts)
    gross_sales = BigDecimal("0")
    allocated_refunds = BigDecimal("0")
    by_variant = Hash.new do |hash, key|
      hash[key] = { gross: BigDecimal("0"), refunds: BigDecimal("0"), item_ids: [] }
    end

    selected.group_by { |fact| fact.fetch(:source_order_id) }.each do |order_id, order_facts|
      order = orders.fetch(order_id)
      payment = payments.fetch(order_id)
      validate_order_and_payment!(order, payment, order_facts, as_of, current, refund_totals)
      refund_amount = BigDecimal(refund_totals.fetch(order_id, zero_refund).amount.to_s)

      order_facts.each do |fact|
        item = order.items.find { |candidate| candidate.id.to_s == fact.fetch(:source_order_item_id) }
        validate_item!(item, fact)
        line_total = BigDecimal(item.line_total_amount.to_s)
        allocation = refund_amount * line_total / BigDecimal(order.total_amount.to_s)
        gross_sales += line_total
        allocated_refunds += allocation
        product = by_variant[fact.fetch(:catalog_variant_id)]
        product[:gross] += line_total
        product[:refunds] += allocation
        product[:item_ids] << item.id.to_s
      end
    end

    {
      gross_sales_vnd: decimal_output(gross_sales),
      allocated_successful_refunds_vnd: decimal_output(allocated_refunds),
      net_sales_vnd: decimal_output(gross_sales - allocated_refunds),
      sales_assurance: "verified_internal_source",
      sales_reason: "Historical Order line snapshots with succeeded Payment refunds allocated pro rata; management estimate only",
      product_sales: by_variant.map do |variant_id, values|
        {
          catalog_variant_id: variant_id,
          gross_sales_vnd: decimal_output(values.fetch(:gross)),
          allocated_successful_refunds_vnd: decimal_output(values.fetch(:refunds)),
          net_sales_vnd: decimal_output(values.fetch(:gross) - values.fetch(:refunds)),
          source_order_item_count: values.fetch(:item_ids).uniq.length
        }
      end.sort_by { |item| item.fetch(:catalog_variant_id) }
    }.freeze
  end

  def distinct_items(facts)
    grouped = facts.group_by { |fact| fact.fetch(:source_order_item_id) }
    grouped.map do |_item_id, occurrences|
      identity = occurrences.map do |fact|
        [ fact.fetch(:source_order_id), fact.fetch(:catalog_variant_id), fact.fetch(:sold_quantity) ]
      end.uniq
      raise ArgumentError unless identity.one?

      occurrences.first
    end
  end

  def validate_order_and_payment!(order, payment, order_facts, as_of, current, refunds)
    snapshot = payment.snapshot
    raise ArgumentError unless order.currency_code == "VND" && snapshot.currency_code == "VND"
    raise ArgumentError unless order.total_amount == order.items.sum(&:line_total_amount)
    raise ArgumentError unless snapshot.target_amount == order.total_amount
    raise ArgumentError unless snapshot.successful_amount == snapshot.target_amount
    raise ArgumentError unless payment.fully_settled_at && payment.fully_settled_at < as_of
    raise ArgumentError if order_facts.any? { |fact| payment.fully_settled_at > fact.fetch(:recognized_at) }

    refund_amount = refunds.fetch(order.id.to_s, zero_refund).amount
    raise ArgumentError if refund_amount > snapshot.refunded_amount
    raise ArgumentError if current && refund_amount != snapshot.refunded_amount
  end

  def validate_item!(item, fact)
    raise ArgumentError unless item
    raise ArgumentError unless item.currency_code == "VND"
    raise ArgumentError unless item.variant_id.to_s == fact.fetch(:catalog_variant_id)
    raise ArgumentError unless item.quantity == fact.fetch(:sold_quantity)
  end

  def zero_refund
    Payments::Application::Ports::ManagementRefundReadModel::RefundTotal.new(
      order_id: "none", amount: 0, currency_code: "VND"
    )
  end

  def empty_report
    {
      gross_sales_vnd: "0.0",
      allocated_successful_refunds_vnd: "0.0",
      net_sales_vnd: "0.0",
      sales_assurance: "verified_internal_source",
      sales_reason: "No Inventory consumption occurred in the selected cohort",
      product_sales: []
    }.freeze
  end

  def missing_report(reason)
    {
      gross_sales_vnd: nil,
      allocated_successful_refunds_vnd: nil,
      net_sales_vnd: nil,
      sales_assurance: "missing_input",
      sales_reason: reason,
      product_sales: []
    }.freeze
  end

  def decimal_output(value)
    value.to_s("F")
  end
end
