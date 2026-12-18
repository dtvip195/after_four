require "rails_helper"

RSpec.describe Platform::MobileCommandRecovery::Application::UseCases::ReconcileMobileCommands do
  class RecordingMobileCommandLookup < Platform::MobileCommandRecovery::Application::Ports::CommittedCommandLookup
    attr_reader :calls

    def initialize(receipt: nil)
      @receipt = receipt
      @calls = []
    end

    def call(**attributes)
      @calls << attributes
      @receipt
    end
  end

  let(:receipt) do
    { type: "order", id: SecureRandom.uuid, version: 3, committed_at: Time.current }
  end
  let(:lookup) { RecordingMobileCommandLookup.new(receipt:) }
  let(:lookups) do
    described_class::OPERATION_RESOLVERS.values.map(&:first).uniq.index_with { lookup }
  end
  subject(:use_case) { described_class.new(lookups:) }

  it "has an authoritative resolver and target contract for every mobile operation" do
    expect(described_class::OPERATION_RESOLVERS.keys).to contain_exactly(
      "order.create", "order.item.add", "order.item.quantity.change", "order.item.remove",
      "order.reprice", "order.table_reference.change", "order.confirm",
      "payment.cash.confirm", "order.cancellation.request",
      "payment.evidence.customer_claim", "payment.evidence.bank_observation",
      "payment.reconciliation.approve", "payment.reconciliation.reject",
      "payment.reconciliation.reopen", "payment.refund.request", "payment.refund.approve",
      "payment.refund.execute", "payment.refund.fail",
      "cash.session.open", "cash.session.count", "preparation.item.start",
      "preparation.item.complete", "preparation.ticket.complete", "preparation.handoff.ready",
      "preparation.handoff.complete", "catalog.availability.change", "customer.register",
      "print_job.create", "print_job.reprint.create", "print_job.submit_to_system_dialog",
      "print_job.failed", "print_job.unknown", "print_job.interrupted.mark_unknown"
    )
    expect(described_class::TARGET_CONTRACTS.keys).to contain_exactly(*described_class::OPERATION_RESOLVERS.keys)
    adapters = {
      orders: Orders::Infrastructure::Persistence::ActiveRecordMobileCommandLookup,
      payments: Payments::Infrastructure::Persistence::ActiveRecordMobileCommandLookup,
      cash_management: CashManagement::Infrastructure::Persistence::ActiveRecordMobileCommandLookup,
      preparation: Preparation::Infrastructure::Persistence::ActiveRecordMobileCommandLookup,
      catalog: Catalog::Infrastructure::Persistence::ActiveRecordMobileCommandLookup,
      customers: Customers::Infrastructure::Persistence::ActiveRecordMobileCommandLookup,
      operations: Operations::Infrastructure::Persistence::ActiveRecordMobileCommandLookup
    }
    adapters.each do |name, adapter|
      expected = described_class::OPERATION_RESOLVERS.filter_map do |operation, (resolver, _target)|
        operation if resolver == name
      end
      expect(adapter::SUPPORTED_OPERATIONS).to contain_exactly(*expected)
    end
  end

  it "returns only committed receipt metadata and forwards exact authenticated scope" do
    branch_id = SecureRandom.uuid
    actor_id = SecureRandom.uuid
    brand_id = SecureRandom.uuid
    result = use_case.call(
      commands: [ {
        "intent_id" => "intent-1", "operation" => "order.confirm",
        "target" => { "kind" => "order", "order_id" => SecureRandom.uuid },
        "idempotency_key" => "mobile-command-key-0001"
      } ],
      brand_id:, branch_id:, actor_id:
    ).first

    expect(result).to have_attributes(
      intent_id: "intent-1", outcome: "committed", resource: include(type: "order", version: 3)
    )
    expect(lookup.calls).to contain_exactly(include(
      operation: "order.confirm", brand_id:, branch_id:, actor_id:,
      idempotency_key: "mobile-command-key-0001"
    ))
  end

  it "returns unknown rather than treating an absent receipt as proof of no commit" do
    unknown_lookup = RecordingMobileCommandLookup.new
    branch_id = SecureRandom.uuid
    result = described_class.new(lookups: lookups.transform_values { unknown_lookup }).call(
      commands: [ {
        "intent_id" => "intent-1", "operation" => "cash.session.open",
        "target" => { "kind" => "branch", "branch_id" => branch_id },
        "idempotency_key" => "mobile-command-key-0001"
      } ],
      brand_id: SecureRandom.uuid, branch_id:, actor_id: SecureRandom.uuid
    ).first

    expect(result).to have_attributes(outcome: "unknown", resource: nil, committed_at: nil)
  end

  it "reports failed only when a durable lookup receipt proves the command failed" do
    failed_lookup = RecordingMobileCommandLookup.new(receipt: receipt.merge(outcome: "failed"))
    result = described_class.new(lookups: lookups.transform_values { failed_lookup }).call(
      commands: [ {
        "intent_id" => "intent-refund-failed", "operation" => "payment.refund.fail",
        "target" => {
          "kind" => "payment_refund", "order_id" => SecureRandom.uuid,
          "refund_id" => SecureRandom.uuid
        },
        "idempotency_key" => "mobile-command-key-refund-failure"
      } ],
      brand_id: SecureRandom.uuid, branch_id: SecureRandom.uuid, actor_id: SecureRandom.uuid
    ).first

    expect(result).to have_attributes(
      outcome: "failed", resource: include(type: "order"), committed_at: receipt.fetch(:committed_at)
    )
  end

  it "fails closed for unknown operations, wrong targets and oversized batches" do
    base = {
      "intent_id" => "intent-1", "operation" => "order.confirm",
      "target" => { "kind" => "order", "order_id" => SecureRandom.uuid },
      "idempotency_key" => "mobile-command-key-0001"
    }
    scope = { brand_id: SecureRandom.uuid, branch_id: SecureRandom.uuid, actor_id: SecureRandom.uuid }

    expect { use_case.call(commands: [ base.merge("operation" => "invented") ], **scope) }
      .to raise_error(Platform::MobileCommandRecovery::Application::Errors::InvalidRequest)
    expect { use_case.call(commands: [ base.merge("target" => { "kind" => "branch" }) ], **scope) }
      .to raise_error(Platform::MobileCommandRecovery::Application::Errors::InvalidRequest)
    expect { use_case.call(commands: [ base.merge("target" => base["target"].merge("extra" => "value")) ], **scope) }
      .to raise_error(Platform::MobileCommandRecovery::Application::Errors::InvalidRequest)
    expect { use_case.call(commands: [ base.merge("target" => { "kind" => "order", "order_id" => "not-a-uuid" }) ], **scope) }
      .to raise_error(Platform::MobileCommandRecovery::Application::Errors::InvalidRequest)
    expect { use_case.call(commands: Array.new(51, base), **scope) }
      .to raise_error(Platform::MobileCommandRecovery::Application::Errors::InvalidRequest)
  end

  it "rejects Branch targets outside the authenticated scope" do
    expect {
      use_case.call(
        commands: [ {
          "intent_id" => "intent-1", "operation" => "order.create",
          "target" => { "kind" => "branch", "branch_id" => SecureRandom.uuid },
          "idempotency_key" => "mobile-command-key-0001"
        } ],
        brand_id: SecureRandom.uuid, branch_id: SecureRandom.uuid, actor_id: SecureRandom.uuid
      )
    }.to raise_error(Platform::MobileCommandRecovery::Application::Errors::InvalidRequest)
  end

  it "binds Order Item reconciliation to both the Order and exact resulting Item" do
    order_id = SecureRandom.uuid
    item_id = SecureRandom.uuid
    receipt = instance_double(
      Orders::Infrastructure::Persistence::OrderOperationReceiptRecord,
      order_id:, result_item_id: item_id, result_order_version: 2, occurred_at: Time.current
    )
    lookup = Orders::Infrastructure::Persistence::ActiveRecordMobileCommandLookup.new
    attributes = {
      operation: "order.item.remove", brand_id: SecureRandom.uuid,
      branch_id: SecureRandom.uuid, actor_id: SecureRandom.uuid,
      idempotency_key: "mobile-command-key-0001"
    }
    expect(Orders::Infrastructure::Persistence::OrderOperationReceiptRecord).to receive(:find_by).twice.with(
      branch_id: attributes.fetch(:branch_id), actor_id: attributes.fetch(:actor_id),
      idempotency_key: attributes.fetch(:idempotency_key), operation_type: "item_remove"
    ).and_return(receipt)

    expect(lookup.call(**attributes, target: { "order_id" => order_id, "item_id" => item_id }))
      .to include(type: "order", id: order_id, version: 2)
    expect(lookup.call(**attributes, target: { "order_id" => order_id, "item_id" => SecureRandom.uuid }))
      .to be_nil
  end

  it "uses schema-backed receipt dimensions for every context adapter" do
    required_columns = {
      Orders::Infrastructure::Persistence::OrderOperationReceiptRecord => %w[
        branch_id actor_id idempotency_key operation_type order_id result_item_id
        result_order_version occurred_at
      ],
      Orders::Infrastructure::Persistence::OrderCancellationCaseRecord => %w[
        brand_id branch_id requested_by_actor_id request_idempotency_key order_id requested_at lock_version
      ],
      Orders::Infrastructure::Persistence::OrderTableReferenceChangeRecord => %w[
        brand_id branch_id actor_id idempotency_key order_id occurred_at
      ],
      Payments::Infrastructure::Persistence::PaymentSettlementTransitionContextRecord => %w[
        brand_id branch_id actor_id order_id idempotency_key payment_method payment_attempt_id completed_at
      ],
      Payments::Infrastructure::Persistence::ReconciliationEvidenceRecord => %w[
        brand_id branch_id order_id recorded_by_actor_id idempotency_key source_type created_at
      ],
      Payments::Infrastructure::Persistence::ReconciliationCaseRecord => %w[
        brand_id branch_id order_id evidence_id
      ],
      Payments::Infrastructure::Persistence::ReconciliationDecisionRecord => %w[
        payment_reconciliation_case_id actor_id idempotency_key decision decided_at
      ],
      Payments::Infrastructure::Persistence::RefundRecord => %w[
        brand_id branch_id order_id requested_by_actor_id request_idempotency_key requested_at
      ],
      Payments::Infrastructure::Persistence::RefundApprovalRecord => %w[
        payment_refund_id actor_id idempotency_key approved_at
      ],
      Payments::Infrastructure::Persistence::RefundExecutionAttemptRecord => %w[
        payment_refund_id actor_id idempotency_key outcome executed_at
      ],
      CashManagement::Infrastructure::Persistence::CashSessionRecord => %w[
        brand_id branch_id custodian_actor_id open_idempotency_key opened_at lock_version
      ],
      CashManagement::Infrastructure::Persistence::CashCountRecord => %w[
        brand_id branch_id actor_id idempotency_key cash_session_id counted_at
      ],
      Preparation::Infrastructure::Persistence::PreparationExecutionReceiptRecord => %w[
        brand_id branch_id actor_id idempotency_key operation_type preparation_ticket_id
        preparation_item_id result_ticket_version occurred_at
      ],
      Preparation::Infrastructure::Persistence::PreparationHandoffEventRecord => %w[
        brand_id branch_id actor_id idempotency_key event_type preparation_handoff_id occurred_at
      ],
      Preparation::Infrastructure::Persistence::PreparationHandoffRecord => %w[
        brand_id branch_id preparation_ticket_id lock_version
      ],
      Catalog::Infrastructure::Persistence::BranchAvailabilityEventRecord => %w[
        brand_id branch_id actor_id idempotency_key catalog_variant_id catalog_branch_assortment_id occurred_at
      ],
      Catalog::Infrastructure::Persistence::BranchAssortmentRecord => %w[
        brand_id branch_id variant_id lock_version
      ],
      Customers::Infrastructure::Persistence::CustomerProfileRecord => %w[
        brand_id created_branch_id created_by_actor_id creation_idempotency_key lock_version created_at
      ],
      Operations::Infrastructure::Persistence::PrintJobRecord => %w[
        brand_id branch_id requested_by_actor_id request_idempotency_key source_kind source_id
        original_print_job_id requested_at lock_version
      ],
      Operations::Infrastructure::Persistence::PrintJobEventRecord => %w[
        brand_id branch_id actor_id idempotency_key event_type operations_print_job_id occurred_at
      ]
    }

    required_columns.each do |record, columns|
      expect(record.column_names).to include(*columns), "#{record} is missing a reconciliation dimension"
    end
  end

  it "binds financially and physically significant lookups to authenticated scope and target identity" do
    scope = {
      brand_id: SecureRandom.uuid, branch_id: SecureRandom.uuid,
      actor_id: SecureRandom.uuid, idempotency_key: "mobile-command-key-0001"
    }
    order_id = SecureRandom.uuid
    expect(Payments::Infrastructure::Persistence::PaymentSettlementTransitionContextRecord).to receive(:find_by).with(
      **scope, order_id:, payment_method: "cash"
    ).and_return(nil)
    expect(Preparation::Infrastructure::Persistence::PreparationExecutionReceiptRecord).to receive(:find_by).with(
      scope.merge(
        operation_type: "item_complete", preparation_ticket_id: "ticket-id", preparation_item_id: "item-id"
      )
    ).and_return(nil)
    expect(Operations::Infrastructure::Persistence::PrintJobEventRecord).to receive(:find_by).with(
      **scope, event_type: "failed", operations_print_job_id: "print-job-id"
    ).and_return(nil)

    Payments::Infrastructure::Persistence::ActiveRecordMobileCommandLookup.new.call(
      operation: "payment.cash.confirm", target: { "order_id" => order_id }, **scope
    )
    Preparation::Infrastructure::Persistence::ActiveRecordMobileCommandLookup.new.call(
      operation: "preparation.item.complete",
      target: { "kind" => "preparation_item", "ticket_id" => "ticket-id", "item_id" => "item-id" }, **scope
    )
    Operations::Infrastructure::Persistence::ActiveRecordMobileCommandLookup.new.call(
      operation: "print_job.failed", target: { "print_job_id" => "print-job-id" }, **scope
    )
  end


  it "binds refund failure evidence to the exact tenant, actor, target and idempotency key" do
    scope = {
      brand_id: SecureRandom.uuid, branch_id: SecureRandom.uuid,
      actor_id: SecureRandom.uuid, idempotency_key: "mobile-refund-failure-key-001"
    }
    target = { "order_id" => SecureRandom.uuid, "refund_id" => SecureRandom.uuid }
    refund = instance_double(Payments::Infrastructure::Persistence::RefundRecord, id: target["refund_id"])
    attempt = instance_double(
      Payments::Infrastructure::Persistence::RefundExecutionAttemptRecord,
      outcome: "failed", executed_at: Time.current
    )
    expect(Payments::Infrastructure::Persistence::RefundRecord).to receive(:find_by).with(
      id: target["refund_id"], brand_id: scope.fetch(:brand_id),
      branch_id: scope.fetch(:branch_id), order_id: target["order_id"]
    ).and_return(refund)
    expect(Payments::Infrastructure::Persistence::RefundExecutionAttemptRecord).to receive(:find_by).with(
      payment_refund_id: target["refund_id"], actor_id: scope.fetch(:actor_id),
      idempotency_key: scope.fetch(:idempotency_key)
    ).and_return(attempt)

    result = Payments::Infrastructure::Persistence::ActiveRecordMobileCommandLookup.new.call(
      operation: "payment.refund.fail", target:, **scope
    )

    expect(result).to include(type: "payment_refund", id: target["refund_id"], outcome: "failed")
  end
end
