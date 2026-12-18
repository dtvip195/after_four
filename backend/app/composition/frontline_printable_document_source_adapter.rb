class FrontlinePrintableDocumentSourceAdapter
  include Operations::Application::Ports::PrintableDocumentSource
  Port = Operations::Application::Ports::PrintableDocumentSource

  def fetch(source_kind:, source_id:, branch_id:, read_scope:)
    case source_kind
    when "customer_receipt" then customer_receipt(source_id, branch_id, read_scope)
    when "preparation_ticket" then preparation_ticket(source_id, branch_id, read_scope)
    else raise Port::NotFound
    end
  end

  private

  def customer_receipt(order_id, branch_id, read_scope)
    branch_reference = Orders::Application::Contracts::BranchReference.new(branch_id)
    order_result = OrderingComposition.order_read_query.call(
      branch_reference: branch_reference,
      order_reference: Orders::Application::Contracts::OrderReference.new(order_id),
      read_scope:
    )
    raise Port::NotFound unless order_result.found?

    payment_result = PaymentComposition.payment_status_query(read_scope:).call(
      branch_reference: Payments::Application::Contracts::BranchReference.new(branch_id),
      order_reference: Payments::Application::Contracts::OrderReference.new(order_id)
    )
    raise Port::NotFound unless payment_result.found?
    payment = payment_result.payment
    unless %w[fully_paid partially_refunded fully_refunded].include?(payment.funding_status)
      raise Port::NotPrintable
    end
    order = order_result.order
    Port::Document.new(
      source_kind: "customer_receipt",
      source_id: order.id,
      source_number: order.order_number,
      snapshot: {
        "document_type" => "customer_receipt",
        "order_number" => order.order_number,
        "service_channel" => order.channel,
        "table_reference" => order.table_reference,
        "items" => order.items.map do |item|
          {
            "name" => "#{item.product_name} · #{item.variant_name}",
            "quantity" => item.quantity,
            "unit_amount" => item.unit_price_amount,
            "line_amount" => item.line_total_amount,
            "note" => item.note
          }
        end,
        "total_amount" => order.total_amount,
        "currency_code" => order.currency_code,
        "funding_status" => payment.funding_status,
        "successful_amount" => payment.successful_amount,
        "refunded_amount" => payment.refunded_amount,
        "settled_at" => payment.fully_settled_at&.iso8601(6),
        "captured_at" => Time.current.iso8601(6)
      }
    )
  rescue ArgumentError
    raise Port::NotFound
  end

  def preparation_ticket(ticket_id, branch_id, read_scope)
    result = PreparationComposition.preparation_ticket_query.call(
      branch_reference: Preparation::Application::Contracts::BranchReference.new(branch_id),
      ticket_reference: Preparation::Application::Contracts::PreparationTicketReference.new(ticket_id),
      visibility_scope: PreparationOrderVisibilityScopeAdapter.new.call(read_scope:)
    )
    raise Port::NotFound unless result.found?

    ticket = result.ticket
    order_result = OrderingComposition.order_read_query.call(
      branch_reference: Orders::Application::Contracts::BranchReference.new(branch_id),
      order_reference: Orders::Application::Contracts::OrderReference.new(ticket.order_id),
      read_scope:
    )
    raise Port::NotFound unless order_result.found?

    Port::Document.new(
      source_kind: "preparation_ticket",
      source_id: ticket.id,
      source_number: ticket.order_number,
      snapshot: {
        "document_type" => "preparation_ticket",
        "order_number" => ticket.order_number,
        "service_channel" => ticket.service_channel,
        "table_reference" => ticket.table_reference,
        "status" => ticket.status,
        "items" => ticket.items.map do |item|
          {
            "name" => "#{item.product_name} · #{item.variant_name}",
            "quantity" => item.quantity,
            "modifiers" => item.modifier_snapshot,
            "note" => item.note
          }
        end,
        "captured_at" => Time.current.iso8601(6)
      }
    )
  rescue ArgumentError
    raise Port::NotFound
  end
end
