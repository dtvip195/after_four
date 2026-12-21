require "rails_helper"

RSpec.describe "POS API dependency boundary" do
  let(:backend_root) { Rails.root }
  let(:controller_capabilities) do
    {
      "catalog_controller.rb" => %w[CATALOG_MENU_READ],
      "branch_availability_controller.rb" => %w[
        CATALOG_AVAILABILITY_MANAGE
        CATALOG_AVAILABILITY_READ
      ],
      "orders_controller.rb" => %w[ORDERS_READ],
      "payments_controller.rb" => %w[PAYMENTS_READ],
      "payment_operations_controller.rb" => %w[
        PAYMENTS_BANK_OBSERVE
        PAYMENTS_CASH_CONFIRM
        PAYMENTS_EVIDENCE_SUBMIT
        PAYMENTS_RECONCILIATION_APPROVE
        PAYMENTS_REFUND_APPROVE
        PAYMENTS_REFUND_EXECUTE
        PAYMENTS_REFUND_REQUEST
        PAYMENTS_REVIEW_READ
      ],
      "preparation_dispatches_controller.rb" => %w[PREPARATION_DISPATCH_READ],
      "preparation_tickets_controller.rb" => %w[PREPARATION_WORK_READ],
      "preparation_handoffs_controller.rb" => %w[
        PREPARATION_HANDOFF_EXECUTE
        PREPARATION_HANDOFF_READ
      ],
      "print_jobs_controller.rb" => %w[
        PRINT_JOBS_EXECUTE
        PRINT_JOBS_READ
      ]
    }
  end
  let(:controller_authorization_adapters) do
    {
      "cash_sessions_controller.rb" => "CashOperationAuthorizationAdapter",
      "daily_closings_controller.rb" => "DailyClosingAuthorizationAdapter",
      "order_cancellations_controller.rb" => "OrderOperationalAuthorizationAdapter",
      "preparation_remakes_controller.rb" => "RemakeAuthorizationAdapter"
    }
  end

  it "exposes only the ninety-six approved Branch-scoped operational routes" do
    routes = Rails.application.routes.routes.filter_map do |route|
      path = route.path.spec.to_s
      next unless path.start_with?("/api/v1/branches/")

      [ route.verb, path, route.defaults[:controller], route.defaults[:action] ]
    end

    expect(routes).to contain_exactly(
      [ "GET", "/api/v1/branches/:branch_id/catalog(.:format)", "api/v1/catalog", "index" ],
      [ "GET", "/api/v1/branches/:branch_id/menu(.:format)", "api/v1/catalog", "menu" ],
      [ "GET", "/api/v1/branches/:branch_id/catalog/availability(.:format)",
        "api/v1/branch_availability", "index" ],
      [ "POST", "/api/v1/branches/:branch_id/catalog/variants/:variant_id/availability-changes(.:format)",
        "api/v1/branch_availability", "change" ],
      [ "POST", "/api/v1/branches/:branch_id/catalog-quotes(.:format)", "api/v1/catalog", "quote" ],
      [ "GET", "/api/v1/branches/:branch_id/orders(.:format)", "api/v1/orders", "index" ],
      [ "GET", "/api/v1/branches/:branch_id/orders/:id(.:format)", "api/v1/orders", "show" ],
      [ "POST", "/api/v1/branches/:branch_id/orders(.:format)", "api/v1/order_operations", "create" ],
      [ "POST", "/api/v1/branches/:branch_id/orders/:order_id/items(.:format)",
        "api/v1/order_operations", "add_item" ],
      [ "PATCH", "/api/v1/branches/:branch_id/orders/:order_id/items/:id(.:format)",
        "api/v1/order_operations", "change_item_quantity" ],
      [ "POST", "/api/v1/branches/:branch_id/orders/:order_id/items/:id/removals(.:format)",
        "api/v1/order_operations", "remove_item" ],
      [ "POST", "/api/v1/branches/:branch_id/orders/:order_id/pricing(.:format)",
        "api/v1/order_operations", "reprice" ],
      [ "POST", "/api/v1/branches/:branch_id/orders/:order_id/table-reference-changes(.:format)",
        "api/v1/order_operations", "change_table_reference" ],
      [ "POST", "/api/v1/branches/:branch_id/orders/:order_id/confirmations(.:format)",
        "api/v1/order_operations", "confirm" ],
      [ "GET", "/api/v1/branches/:branch_id/orders/:order_id/payment(.:format)", "api/v1/payments", "show" ],
      [ "GET", "/api/v1/branches/:branch_id/orders/:order_id/bank-transfer-instructions(.:format)",
        "api/v1/payments", "bank_transfer_instructions" ],
      [ "POST", "/api/v1/branches/:branch_id/orders/:order_id/payment-attempts/cash-confirmations(.:format)",
        "api/v1/payment_operations", "confirm_cash" ],
      [ "POST", "/api/v1/branches/:branch_id/orders/:order_id/payment-evidence/customer-claims(.:format)",
        "api/v1/payment_operations", "record_customer_claim" ],
      [ "POST", "/api/v1/branches/:branch_id/orders/:order_id/payment-evidence/bank-observations(.:format)",
        "api/v1/payment_operations", "record_bank_observation" ],
      [ "POST", "/api/v1/branches/:branch_id/orders/:order_id/payment-reconciliation-cases/:case_id/approvals(.:format)",
        "api/v1/payment_operations", "approve_reconciliation" ],
      [ "POST", "/api/v1/branches/:branch_id/orders/:order_id/payment-reconciliation-cases/:case_id/rejections(.:format)",
        "api/v1/payment_operations", "reject_reconciliation" ],
      [ "POST", "/api/v1/branches/:branch_id/orders/:order_id/payment-reconciliation-cases/:case_id/reopenings(.:format)",
        "api/v1/payment_operations", "reopen_reconciliation" ],
      [ "POST", "/api/v1/branches/:branch_id/orders/:order_id/refunds(.:format)",
        "api/v1/payment_operations", "request_refund" ],
      [ "POST", "/api/v1/branches/:branch_id/orders/:order_id/refunds/:refund_id/approvals(.:format)",
        "api/v1/payment_operations", "approve_refund" ],
      [ "POST", "/api/v1/branches/:branch_id/orders/:order_id/refunds/:refund_id/executions(.:format)",
        "api/v1/payment_operations", "execute_refund" ],
      [ "POST", "/api/v1/branches/:branch_id/orders/:order_id/refunds/:refund_id/execution-failures(.:format)",
        "api/v1/payment_operations", "fail_refund_execution" ],
      [ "GET", "/api/v1/branches/:branch_id/orders/:order_id/payment-activity(.:format)",
        "api/v1/payment_operations", "activity" ],
      [ "GET", "/api/v1/branches/:branch_id/orders/:order_id/payment-recovery(.:format)",
        "api/v1/payment_operations", "recovery" ],
      [ "GET", "/api/v1/branches/:branch_id/orders/:order_id/cancellation(.:format)",
        "api/v1/order_cancellations", "show" ],
      [ "POST", "/api/v1/branches/:branch_id/orders/:order_id/cancellations(.:format)",
        "api/v1/order_cancellations", "create" ],
      [ "POST", "/api/v1/branches/:branch_id/orders/:order_id/cancellations/:case_id/approvals(.:format)",
        "api/v1/order_cancellations", "approve" ],
      [ "POST", "/api/v1/branches/:branch_id/orders/:order_id/cancellations/:case_id/closures(.:format)",
        "api/v1/order_cancellations", "close" ],
      [ "GET", "/api/v1/branches/:branch_id/orders/:order_id/cancellations/:case_id/remakes(.:format)",
        "api/v1/preparation_remakes", "index" ],
      [ "POST", "/api/v1/branches/:branch_id/orders/:order_id/cancellations/:case_id/remakes(.:format)",
        "api/v1/preparation_remakes", "create" ],
      [ "POST", "/api/v1/branches/:branch_id/orders/:order_id/cancellations/:case_id/remakes/:remake_id/approvals(.:format)",
        "api/v1/preparation_remakes", "approve" ],
      [ "POST", "/api/v1/branches/:branch_id/orders/:order_id/cancellations/:case_id/remakes/:remake_id/queues(.:format)",
        "api/v1/preparation_remakes", "queue" ],
      [ "POST", "/api/v1/branches/:branch_id/orders/:order_id/cancellations/:case_id/remakes/:remake_id/completions(.:format)",
        "api/v1/preparation_remakes", "complete" ],
      [ "GET", "/api/v1/branches/:branch_id/cash-session(.:format)",
        "api/v1/cash_sessions", "show" ],
      [ "POST", "/api/v1/branches/:branch_id/cash-sessions(.:format)",
        "api/v1/cash_sessions", "create" ],
      [ "POST", "/api/v1/branches/:branch_id/cash-session/counts(.:format)",
        "api/v1/cash_sessions", "count" ],
      [ "POST", "/api/v1/branches/:branch_id/cash-session/closes(.:format)",
        "api/v1/cash_sessions", "close" ],
      [ "POST", "/api/v1/branches/:branch_id/cash-session/forced-closes(.:format)",
        "api/v1/cash_sessions", "force_close" ],
      [ "POST", "/api/v1/branches/:branch_id/cash-session/discrepancy-dispositions(.:format)",
        "api/v1/cash_sessions", "dispose" ],
      [ "POST", "/api/v1/branches/:branch_id/cash-session/handovers(.:format)",
        "api/v1/cash_sessions", "request_handover" ],
      [ "POST", "/api/v1/branches/:branch_id/cash-handovers/:handover_id/acceptances(.:format)",
        "api/v1/cash_sessions", "accept_handover" ],
      [ "POST", "/api/v1/branches/:branch_id/cash-session/movement-authorizations(.:format)",
        "api/v1/cash_sessions", "authorize_movement" ],
      [ "POST", "/api/v1/branches/:branch_id/cash-movement-authorizations/:authorization_id/executions(.:format)",
        "api/v1/cash_sessions", "execute_movement" ],
      [ "POST", "/api/v1/branches/:branch_id/mobile-command-reconciliations(.:format)",
        "api/v1/mobile_command_reconciliations", "create" ],
      [ "GET", "/api/v1/branches/:branch_id/daily-closing(.:format)",
        "api/v1/daily_closings", "show" ],
      [ "GET", "/api/v1/branches/:branch_id/print-jobs(.:format)",
        "api/v1/print_jobs", "index" ],
      [ "POST", "/api/v1/branches/:branch_id/print-jobs(.:format)",
        "api/v1/print_jobs", "create" ],
      [ "POST", "/api/v1/branches/:branch_id/print-jobs/:id/submissions(.:format)",
        "api/v1/print_jobs", "submit" ],
      [ "POST", "/api/v1/branches/:branch_id/print-jobs/:id/confirmations(.:format)",
        "api/v1/print_jobs", "confirm" ],
      [ "POST", "/api/v1/branches/:branch_id/print-jobs/:id/failures(.:format)",
        "api/v1/print_jobs", "fail" ],
      [ "POST", "/api/v1/branches/:branch_id/print-jobs/:id/unknown-outcomes(.:format)",
        "api/v1/print_jobs", "unknown" ],
      [ "POST", "/api/v1/branches/:branch_id/print-jobs/:id/fallbacks(.:format)",
        "api/v1/print_jobs", "fallback" ],
      [ "POST", "/api/v1/branches/:branch_id/daily-closing/provisional(.:format)",
        "api/v1/daily_closings", "prepare" ],
      [ "POST", "/api/v1/branches/:branch_id/daily-closing/finalization(.:format)",
        "api/v1/daily_closings", "finalize" ],
      [ "GET", "/api/v1/branches/:branch_id/operational-stream(.:format)",
        "api/v1/operational_streams", "show" ],
      [ "GET", "/api/v1/branches/:branch_id/operational-anomalies(.:format)",
        "api/v1/operational_anomalies", "show" ],
      [ "GET", "/api/v1/branches/:branch_id/orders/:order_id/preparation(.:format)",
        "api/v1/preparation_dispatches", "show" ],
      [ "GET", "/api/v1/branches/:branch_id/preparation-tickets(.:format)",
        "api/v1/preparation_tickets", "index" ],
      [ "GET", "/api/v1/branches/:branch_id/preparation-tickets/:id(.:format)",
        "api/v1/preparation_tickets", "show" ],
      [ "GET", "/api/v1/branches/:branch_id/preparation-handoffs(.:format)",
        "api/v1/preparation_handoffs", "index" ],
      [ "POST", "/api/v1/branches/:branch_id/preparation-tickets/:ticket_id/readiness-confirmations(.:format)",
        "api/v1/preparation_handoffs", "mark_ready" ],
      [ "POST", "/api/v1/branches/:branch_id/preparation-handoffs/:handoff_id/completions(.:format)",
        "api/v1/preparation_handoffs", "hand_over" ],
      [ "POST", "/api/v1/branches/:branch_id/preparation-handoffs/:handoff_id/issues(.:format)",
        "api/v1/preparation_handoffs", "report_issue" ],
      [ "POST", "/api/v1/branches/:branch_id/preparation-tickets/:ticket_id/items/:id/starts(.:format)",
        "api/v1/preparation_execution", "start_item" ],
      [ "POST",
        "/api/v1/branches/:branch_id/preparation-tickets/:ticket_id/items/:id/completions(.:format)",
        "api/v1/preparation_execution", "complete_item" ],
      [ "POST", "/api/v1/branches/:branch_id/preparation-tickets/:id/completions(.:format)",
        "api/v1/preparation_execution", "complete_ticket" ],
      [ "GET", "/api/v1/branches/:branch_id/inventory(.:format)",
        "api/v1/inventory", "index" ],
      [ "GET", "/api/v1/branches/:branch_id/inventory/cost-report(.:format)",
        "api/v1/inventory", "cost_report" ],
      [ "POST", "/api/v1/branches/:branch_id/inventory/materials(.:format)",
        "api/v1/inventory", "create_material" ],
      [ "POST", "/api/v1/branches/:branch_id/inventory/suppliers(.:format)",
        "api/v1/inventory", "create_supplier" ],
      [ "POST", "/api/v1/branches/:branch_id/inventory/recipes(.:format)",
        "api/v1/inventory", "create_recipe" ],
      [ "POST", "/api/v1/branches/:branch_id/inventory/recipes/:id/submissions(.:format)",
        "api/v1/inventory", "submit_recipe" ],
      [ "POST", "/api/v1/branches/:branch_id/inventory/recipes/:id/approvals(.:format)",
        "api/v1/inventory", "approve_recipe" ],
      [ "POST", "/api/v1/branches/:branch_id/inventory/recipes/:id/activations(.:format)",
        "api/v1/inventory", "activate_recipe" ],
      [ "POST", "/api/v1/branches/:branch_id/inventory/receipts(.:format)",
        "api/v1/inventory", "receive_goods" ],
      [ "POST", "/api/v1/branches/:branch_id/inventory/stocktakes(.:format)",
        "api/v1/inventory", "create_stocktake" ],
      [ "POST", "/api/v1/branches/:branch_id/inventory/stocktakes/:id/postings(.:format)",
        "api/v1/inventory", "post_stocktake" ],
      [ "POST", "/api/v1/branches/:branch_id/inventory/waste-events(.:format)",
        "api/v1/inventory", "record_waste" ],
      [ "GET", "/api/v1/branches/:branch_id/customers(.:format)",
        "api/v1/customers", "index" ],
      [ "POST", "/api/v1/branches/:branch_id/customers(.:format)",
        "api/v1/customers", "create" ],
      [ "GET", "/api/v1/branches/:branch_id/customers/:id(.:format)",
        "api/v1/customers", "show" ],
      [ "PATCH", "/api/v1/branches/:branch_id/customers/:id(.:format)",
        "api/v1/customers", "update" ],
      [ "GET", "/api/v1/branches/:branch_id/customers/:id/purchase-history(.:format)",
        "api/v1/customers", "purchase_history" ],
      [ "POST", "/api/v1/branches/:branch_id/customers/:id/consent-events(.:format)",
        "api/v1/customers", "record_consent" ],
      [ "POST", "/api/v1/branches/:branch_id/customers/:id/service-notes(.:format)",
        "api/v1/customers", "add_note" ],
      [ "POST", "/api/v1/branches/:branch_id/customers/:id/privacy-cases(.:format)",
        "api/v1/customers", "open_privacy_case" ],
      [ "POST", "/api/v1/branches/:branch_id/customers/:id/privacy-cases/:case_id/decisions(.:format)",
        "api/v1/customers", "decide_privacy_case" ],
      [ "POST", "/api/v1/branches/:branch_id/customers/:id/anonymization(.:format)",
        "api/v1/customers", "anonymize" ],
      [ "GET", "/api/v1/branches/:branch_id/customers/:id/loyalty(.:format)",
        "api/v1/loyalty", "show" ],
      [ "POST", "/api/v1/branches/:branch_id/customers/:id/loyalty-adjustment-requests(.:format)",
        "api/v1/loyalty", "request_adjustment" ],
      [ "POST", "/api/v1/branches/:branch_id/loyalty-adjustment-requests/:id/decisions(.:format)",
        "api/v1/loyalty", "decide_adjustment" ],
      [ "POST", "/api/v1/branches/:branch_id/orders/:order_id/customer-association(.:format)",
        "api/v1/customers", "associate_order" ],
      [ "POST", "/api/v1/branches/:branch_id/orders/:order_id/loyalty-redemptions(.:format)",
        "api/v1/loyalty", "redeem" ]
    )
  end

  it "binds each controller to its exact capability and trusted authorization concern" do
    controller_capabilities.each do |filename, capabilities|
      source = File.read(backend_root.join("app/controllers/api/v1", filename))

      expect(source).to include("include IdentitySessionAuthentication")
      expect(source).to include("include PosBusinessAuthorization")
      referenced_capabilities = source.scan(/PosCapability::([A-Z_]+)/).flatten
      expect(referenced_capabilities).not_to be_empty
      expect(referenced_capabilities.uniq).to match_array(capabilities)
      expect(source).not_to match(/params\[.*(?:actor|role|organization|capability)/i)
    end

    controller_authorization_adapters.each do |filename, adapter|
      source = File.read(backend_root.join("app/controllers/api/v1", filename))

      expect(source).to include("include IdentitySessionAuthentication")
      expect(source).to include("include PosBusinessAuthorization")
      expect(source).to include(adapter)
      expect(source).not_to match(/params\[.*(?:actor|role|organization|capability)/i)
    end
  end

  it "allows only the approved read queries from exact composition roots" do
    expected = {
      "ListBrandActiveCatalog" => "pos_catalog_read_composition.rb",
      "ListOrders" => "ordering_composition.rb",
      "GetOrder" => "ordering_composition.rb",
      "GetPaymentStatus" => "payment_composition.rb",
      "GetBankTransferInstructions" => "payment_composition.rb",
      "RecoverPaymentOperations" => "payment_composition.rb",
      "GetPreparationStatus" => "preparation_composition.rb",
      "ListPreparationTickets" => "preparation_composition.rb",
      "GetPreparationTicket" => "preparation_composition.rb"
    }
    composition_files = Dir[backend_root.join("app/composition/*.rb")].sort

    expected.each do |query, filename|
      consumers = composition_files.select do |path|
        File.read(path).include?("::Queries::#{query}")
      end
      expect(consumers).to eq([ backend_root.join("app/composition", filename).to_s ])
    end
  end

  it "keeps controllers and presenters free of persistence and mutation consumers" do
    presentation_files = Dir[backend_root.join("app/{controllers/api/v1,presenters/api/v1}/**/*.rb")]
    forbidden_persistence = /\b(?:ActiveRecord|Infrastructure::Persistence|ApplicationRecord)\b/
    forbidden_use_case = /::UseCases::/

    presentation_files.each do |path|
      source = File.read(path)
      expect(source).not_to match(forbidden_persistence), path
      expect(source).not_to match(forbidden_use_case), path
    end
  end

  it "permits only the exact read composition entry points in each controller" do
    allowed = {
      "catalog_controller.rb" => [
        "CatalogCommercialReadComposition.menu",
        "CatalogCommercialReadComposition.quote",
        "CatalogCommercialReadComposition.scope_for",
        "PosCatalogReadComposition.query"
      ],
      "orders_controller.rb" => [
        "OrderingComposition.order_read_query",
        "OrderingComposition.orders_read_query"
      ],
      "payments_controller.rb" => [
        "PaymentComposition.bank_transfer_instructions_query",
        "PaymentComposition.payment_status_query"
      ],
      "preparation_dispatches_controller.rb" => [ "PreparationComposition.preparation_status_query" ],
      "preparation_tickets_controller.rb" => [
        "PreparationComposition.preparation_ticket_query",
        "PreparationComposition.preparation_tickets_query"
      ]
    }

    allowed.each do |filename, expected_calls|
      source = File.read(backend_root.join("app/controllers/api/v1", filename))
      composition_calls = source.scan(/\b[A-Z][A-Za-z0-9]*Composition\.[a-z][a-z0-9_]*/).uniq

      expect(composition_calls).to match_array(expected_calls), filename
    end
  end

  it "prohibits direct Application Query, Use Case, and Command consumers in Presentation" do
    presentation_files = Dir[backend_root.join("app/{controllers/api/v1,presenters/api/v1}/**/*.rb")]
    direct_application_consumer = /::Application::(?:Queries|UseCases|Commands)::/

    presentation_files.each do |path|
      expect(File.read(path)).not_to match(direct_application_consumer), path
    end
  end

  it "keeps Payment and Preparation scope resolution on Orders Application contracts" do
    adapter_paths = [
      "app/contexts/payments/infrastructure/adapters/orders_bank_transfer_order_reader.rb",
      "app/contexts/payments/infrastructure/adapters/orders_order_scope_resolver.rb",
      "app/composition/preparation_orders_order_scope_resolver.rb"
    ]

    adapter_paths.each do |path|
      source = File.read(backend_root.join(path))
      expect(source).to include("Orders::Application::Contracts")
      expect(source).not_to include("Orders::Infrastructure")
    end
  end

  it "keeps Catalog cross-context orchestration in Application with a Brand Management contract adapter" do
    composition = File.read(backend_root.join("app/composition/pos_catalog_read_composition.rb"))
    query = File.read(
      backend_root.join("app/contexts/catalog/application/queries/list_branch_active_catalog.rb")
    )
    adapter = File.read(
      backend_root.join("app/contexts/catalog/infrastructure/adapters/brand_branch_brand_resolver.rb")
    )

    expect(composition).to include("ListBranchActiveCatalog.new")
    expect(composition).not_to include("def call")
    expect(query).to include("BranchBrandResolver")
    expect(query).not_to match(/BrandManagement::|Infrastructure::/)
    expect(adapter).to include("BrandManagement::Application::Contracts")
    expect(adapter).not_to include("BrandManagement::Infrastructure")
  end

  it "keeps offset pagination out of the exposed mutable read contracts" do
    sources = %w[
      app/controllers/api/v1/orders_controller.rb
      app/controllers/api/v1/catalog_controller.rb
      app/contexts/orders/application/contracts/order_page_request.rb
      app/contexts/orders/infrastructure/persistence/active_record_order_read_model.rb
      app/contexts/catalog/application/contracts/brand_active_catalog_page_request.rb
      app/contexts/catalog/infrastructure/persistence/active_record_brand_active_catalog_reader.rb
      app/controllers/api/v1/preparation_tickets_controller.rb
      app/contexts/preparation/application/contracts/preparation_ticket_page_request.rb
      app/contexts/preparation/infrastructure/persistence/active_record_preparation_ticket_read_model.rb
    ].map { |path| File.read(backend_root.join(path)) }.join("\n")

    expect(sources).not_to match(/\.offset\(|def offset|page_number/)
  end
end
