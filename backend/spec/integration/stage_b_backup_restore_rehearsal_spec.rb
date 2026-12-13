require "rails_helper"
require "digest"
require "json"
require "open3"
require "tmpdir"
require_relative "../support/disposable_migration_database"

RSpec.describe "Stage B backup and restore rehearsal" do
  self.use_transactional_tests = false

  SNAPSHOT_TABLES = %w[
    organizations
    brands
    branches
    users
    orders
    order_items
    payments
    payment_attempts
    payment_reconciliation_evidence
    payment_reconciliation_cases
    payment_refunds
    payment_refund_approvals
    payment_refund_execution_attempts
    cash_drawers
    cash_sessions
    cash_counts
    cash_movements
    preparation_dispatches
    preparation_tickets
    preparation_items
    order_cancellation_cases
    order_operational_case_events
    preparation_cancellation_fences
    preparation_cancellation_consequences
    preparation_remakes
    daily_closing_reports
    audit_events
  ].freeze

  BRANCH_SCOPED_TABLES = %w[
    orders
    payment_reconciliation_evidence
    payment_reconciliation_cases
    payment_refunds
    cash_drawers
    cash_sessions
    cash_counts
    cash_movements
    preparation_dispatches
    preparation_tickets
    order_cancellation_cases
    order_operational_case_events
    preparation_cancellation_fences
    preparation_cancellation_consequences
    preparation_remakes
    daily_closing_reports
    audit_events
  ].freeze

  it "restores representative immutable Stage B financial history without changing its meaning" do
    Dir.mktmpdir("after-four-stage-b-restore-") do |directory|
      archive = File.join(directory, "stage-b-rehearsal.dump")
      backup_id = SecureRandom.uuid
      restore_attempt_id = SecureRandom.uuid

      DisposableMigrationDatabase.open do |source|
        source.load_structure!
        fixture = source.with_active_record_connection { create_representative_dataset! }
        before = integrity_snapshot(source)

        dump_command = [
          "pg_dump", "--format=custom", "--no-owner", "--no-acl",
          "--file", archive, source.name
        ]
        dump_result, dump_duration = timed_command(*dump_command)
        expect(dump_result.status).to be_success, dump_result.stderr
        archive_sha256 = Digest::SHA256.file(archive).hexdigest

        DisposableMigrationDatabase.open do |target|
          restore_command = [
            "pg_restore", "--exit-on-error", "--no-owner", "--no-acl",
            "--dbname", target.name, archive
          ]
          restore_result, restore_duration = timed_command(*restore_command)
          expect(restore_result.status).to be_success, restore_result.stderr

          after = integrity_snapshot(target)
          expect(after).to eq(before)
          expect(target.migration_versions).to eq(DisposableMigrationDatabase::ALL_MIGRATION_VERSIONS)
          expect(target.server_version).to start_with("18.7")
          expect(unvalidated_foreign_keys(target)).to eq([])
          expect(orphan_counts(target).values).to all(eq(0))
          expect(branch_scoped_counts(target, fixture.fetch(:secondary_branch_id)).values).to all(eq(0))
          expect(financial_control_totals(target)).to eq(before.fetch(:financial_control_totals))

          verify_immutable_history!(target, fixture)
          verify_idempotency_survived!(target, fixture)

          evidence = {
            rehearsal: "stage_b_backup_restore_v1",
            backup_id: backup_id,
            restore_attempt_id: restore_attempt_id,
            generation: 1,
            source_database: source.name,
            target_database: target.name,
            source_postgresql_version: source.server_version,
            target_postgresql_version: target.server_version,
            backup_command: redact_temporary_path(dump_command, archive),
            restore_command: redact_temporary_path(restore_command, archive),
            backup_exit_status: dump_result.status.exitstatus,
            restore_exit_status: restore_result.status.exitstatus,
            backup_duration_ms: milliseconds(dump_duration),
            restore_duration_ms: milliseconds(restore_duration),
            archive_sha256: archive_sha256,
            archive_bytes: File.size(archive),
            table_counts: before.fetch(:table_counts),
            table_hashes: before.fetch(:table_hashes),
            financial_control_totals: before.fetch(:financial_control_totals),
            orphan_counts: orphan_counts(target),
            unvalidated_foreign_keys: unvalidated_foreign_keys(target),
            secondary_branch_stage_b_rows: branch_scoped_counts(
              target, fixture.fetch(:secondary_branch_id)
            ).values.sum,
            immutable_history_probes: 4,
            idempotency_replay_probes: 1
          }
          RSpec.configuration.reporter.message(
            "STAGE_B_BACKUP_RESTORE_EVIDENCE=#{JSON.generate(evidence)}"
          )
        end
      end
    end
  end

  private

  def create_representative_dataset!
    organization = create(:organization_record, name: "Stage B Restore Organization")
    brand = create(:brand_record, organization: organization, name: "Stage B Restore Brand")
    branch = create(
      :branch_record,
      brand: brand,
      name: "Stage B Restore Primary Branch",
      timezone_name: "Asia/Ho_Chi_Minh"
    )
    secondary_branch = create(
      :branch_record,
      brand: brand,
      name: "Stage B Restore Isolation Branch",
      timezone_name: "Asia/Ho_Chi_Minh"
    )
    actor = create(
      :identity_user_record,
      organization_id: organization.id,
      username: "stage-b-restore-owner"
    )
    refund_executor = create(
      :identity_user_record,
      organization_id: organization.id,
      username: "stage-b-restore-refund-executor"
    )
    occurred_at = Time.utc(2026, 12, 12, 12, 0, 0)

    cash = create_settled_order!(
      branch:, actor:, amount: 50_000, method: "cash", key: "restore-cash",
      occurred_at:
    )
    bank = create_settled_order!(
      branch:, actor:, amount: 80_000, method: "bank_transfer", key: "restore-bank",
      occurred_at:, refunded_amount: 10_000
    )
    bank_refund = create_refund_history!(
      organization:, branch:, actor:, executor: refund_executor,
      order: bank.fetch(:order), payment: bank.fetch(:payment),
      amount: 10_000, method: "bank_transfer_manual", key: "restore-bank-refund",
      occurred_at:
    )
    unmatched = create_unmatched_bank_history!(
      organization:, branch:, actor:, occurred_at:
    )
    cancelled = create_cancelled_remake_history!(
      organization:, branch:, actor:, refund_executor:, occurred_at:
    )
    cash_history = create_cash_history!(
      organization:, branch:, actor:, occurred_at:,
      receipt_attempts: [ cash.fetch(:attempt), cancelled.fetch(:attempt) ],
      refund: cancelled.fetch(:refund),
      refund_execution: cancelled.fetch(:refund_execution)
    )
    closings = create_daily_closing_revisions!(
      organization:, branch:, actor:, occurred_at:, cash:, bank:, bank_refund:,
      unmatched:, cancelled:, cash_history:
    )
    create_audit_history!(
      branch:, actor:, occurred_at:, cash:, bank:, bank_refund:, cancelled:, closings:
    )

    {
      organization_id: organization.id.to_s,
      branch_id: branch.id.to_s,
      secondary_branch_id: secondary_branch.id.to_s,
      actor_id: actor.id.to_s,
      refund_executor_id: refund_executor.id.to_s,
      payment_attempt_id: cash.fetch(:attempt).id.to_s,
      cash_movement_id: cash_history.fetch(:receipt_movements).first.id.to_s,
      cancellation_event_id: cancelled.fetch(:event).id.to_s,
      refund_execution_attempt_id: bank_refund.fetch(:execution).id.to_s,
      daily_closing_report_id: closings.fetch(:correction).id.to_s
    }
  end

  def create_settled_order!(branch:, actor:, amount:, method:, key:, occurred_at:, refunded_amount: 0)
    result = nil
    ActiveRecord::Base.transaction do
      order, item = create_confirmed_order!(
        branch:, actor:, amount:, key:, occurred_at:
      )
      payment = Payments::Infrastructure::Persistence::PaymentRecord.create!(
        order_id: order.id,
        funding_status: refunded_amount.positive? ? "partially_refunded" : "fully_paid",
        attempt_activity: "idle",
        target_amount: amount,
        successful_amount: amount,
        refunded_amount: refunded_amount,
        currency_code: "VND",
        fully_settled_at: occurred_at,
        created_at: occurred_at - 1.minute,
        updated_at: occurred_at
      )
      attempt = Payments::Infrastructure::Persistence::PaymentAttemptRecord.create!(
        payment_id: payment.id,
        method: method,
        status: "succeeded",
        requested_amount: amount,
        confirmed_amount: amount,
        currency_code: "VND",
        idempotency_key: "stage-b-restore-attempt-#{key}",
        confirmed_by_actor_id: actor.id,
        confirmed_at: occurred_at,
        created_at: occurred_at - 1.minute,
        updated_at: occurred_at
      )
      result = { order:, item:, payment:, attempt: }
    end
    result
  end

  def create_unmatched_bank_history!(organization:, branch:, actor:, occurred_at:)
    order = nil
    item = nil
    payment = nil
    attempt = nil
    evidence = nil
    reconciliation_case = nil
    ActiveRecord::Base.transaction do
      order, item = create_confirmed_order!(
        branch:, actor:, amount: 25_000, key: "restore-unmatched", occurred_at:
      )
      payment = Payments::Infrastructure::Persistence::PaymentRecord.create!(
        order_id: order.id,
        funding_status: "unpaid",
        attempt_activity: "reconciliation_required",
        target_amount: 25_000,
        successful_amount: 0,
        refunded_amount: 0,
        currency_code: "VND",
        created_at: occurred_at,
        updated_at: occurred_at
      )
      attempt = Payments::Infrastructure::Persistence::PaymentAttemptRecord.create!(
        payment_id: payment.id,
        method: "bank_transfer",
        status: "unknown",
        requested_amount: 25_000,
        currency_code: "VND",
        idempotency_key: "stage-b-restore-attempt-unmatched",
        created_at: occurred_at,
        updated_at: occurred_at
      )
      evidence = Payments::Infrastructure::Persistence::ReconciliationEvidenceRecord.create!(
        organization_id: organization.id,
        branch_id: branch.id,
        order_id: order.id,
        payment_id: payment.id,
        source_type: "bank_observation",
        classification: "unmatched",
        amount: 25_000,
        currency_code: "VND",
        external_reference_digest: Digest::SHA256.hexdigest("unmatched-external-reference"),
        evidence_digest: Digest::SHA256.hexdigest("unmatched-evidence"),
        idempotency_key: "stage-b-restore-bank-evidence-unmatched",
        recorded_by_actor_id: actor.id,
        observed_at: occurred_at,
        created_at: occurred_at,
        updated_at: occurred_at
      )
      reconciliation_case = Payments::Infrastructure::Persistence::ReconciliationCaseRecord.create!(
        organization_id: organization.id,
        branch_id: branch.id,
        order_id: order.id,
        payment_id: payment.id,
        evidence_id: evidence.id,
        classification: "unmatched",
        status: "open",
        opened_by_actor_id: actor.id,
        opened_at: occurred_at,
        created_at: occurred_at,
        updated_at: occurred_at
      )
    end
    { order:, item:, payment:, attempt:, evidence:, reconciliation_case: }
  end

  def create_refund_history!(
    organization:, branch:, actor:, executor:, order:, payment:, amount:, method:, key:, occurred_at:
  )
    refund = nil
    approval = nil
    execution = nil
    ActiveRecord::Base.transaction do
      refund = Payments::Infrastructure::Persistence::RefundRecord.create!(
        id: SecureRandom.uuid,
        organization_id: organization.id,
        branch_id: branch.id,
        order_id: order.id,
        payment_id: payment.id,
        amount: amount,
        currency_code: "VND",
        refund_method: method,
        status: "succeeded",
        request_idempotency_key: "stage-b-restore-refund-#{key}",
        requested_by_actor_id: actor.id,
        requested_at: occurred_at + 10.minutes,
        approved_at: occurred_at + 11.minutes,
        succeeded_at: occurred_at + 12.minutes,
        created_at: occurred_at + 10.minutes,
        updated_at: occurred_at + 12.minutes
      )
      approval = Payments::Infrastructure::Persistence::RefundApprovalRecord.create!(
        payment_refund_id: refund.id,
        payment_id: payment.id,
        actor_id: executor.id,
        session_id: SecureRandom.uuid,
        correlation_id: SecureRandom.uuid,
        role_assignment_reference: SecureRandom.uuid,
        assurance_reference: SecureRandom.uuid,
        capability: "pos.refunds.approve",
        authority_kind: "owner",
        idempotency_key: "stage-b-restore-refund-approval-#{key}",
        transaction_id: 1,
        approved_at: occurred_at + 11.minutes,
        created_at: occurred_at + 11.minutes,
        updated_at: occurred_at + 11.minutes
      )
      execution = Payments::Infrastructure::Persistence::RefundExecutionAttemptRecord.create!(
        payment_refund_id: refund.id,
        payment_id: payment.id,
        attempt_sequence: 1,
        outcome: "succeeded",
        refund_method: method,
        evidence_digest: Digest::SHA256.hexdigest("refund-evidence-#{key}"),
        external_reference_digest: method == "bank_transfer_manual" ?
          Digest::SHA256.hexdigest("refund-external-reference-#{key}") : nil,
        idempotency_key: "stage-b-restore-refund-execution-#{key}",
        actor_id: actor.id,
        session_id: SecureRandom.uuid,
        correlation_id: SecureRandom.uuid,
        role_assignment_reference: SecureRandom.uuid,
        assurance_reference: SecureRandom.uuid,
        capability: "pos.refunds.execute",
        authority_kind: "owner",
        transaction_id: 2,
        executed_at: occurred_at + 12.minutes,
        created_at: occurred_at + 12.minutes,
        updated_at: occurred_at + 12.minutes
      )
    end
    { refund:, approval:, execution: }
  end

  def create_cancelled_remake_history!(organization:, branch:, actor:, refund_executor:, occurred_at:)
    settlement = create_settled_order!(
      branch:, actor:, amount: 40_000, method: "cash", key: "restore-cancelled",
      occurred_at:
    )
    order = settlement.fetch(:order)
    payment = settlement.fetch(:payment)
    source_item = settlement.fetch(:item)
    dispatch = Preparation::Infrastructure::Persistence::DispatchRecord.create!(
      order_id: order.id,
      payment_id: payment.id,
      branch_id: branch.id,
      status: "dispatched",
      idempotency_key: "stage-b-restore-dispatch",
      requested_at: occurred_at,
      dispatched_at: occurred_at,
      created_at: occurred_at,
      updated_at: occurred_at
    )
    ticket = Preparation::Infrastructure::Persistence::PreparationTicketRecord.create!(
      id: SecureRandom.uuid,
      preparation_dispatch_id: dispatch.id,
      order_id: order.id,
      organization_id: organization.id,
      branch_id: branch.id,
      order_number_snapshot: order.order_number,
      service_channel: order.channel,
      source_snapshot_fingerprint: Digest::SHA256.hexdigest("restore-preparation-ticket"),
      status: "in_progress",
      accepted_at: occurred_at + 1.minute,
      started_at: occurred_at + 2.minutes,
      created_at: occurred_at + 1.minute,
      updated_at: occurred_at + 2.minutes
    )
    preparation_item = Preparation::Infrastructure::Persistence::PreparationItemRecord.create!(
      id: SecureRandom.uuid,
      preparation_ticket_id: ticket.id,
      order_id: order.id,
      source_order_item_id: source_item.id,
      product_id: source_item.product_id,
      product_name_snapshot: source_item.product_name_snapshot,
      variant_id: source_item.variant_id,
      variant_name_snapshot: source_item.variant_name_snapshot,
      modifier_snapshot: source_item.modifier_snapshot,
      source_confirmed_at: source_item.confirmed_at,
      source_price_version_id: source_item.price_version_id,
      source_publication_decision_reference: source_item.publication_decision_reference,
      source_quote_evidence_fingerprint: source_item.quote_evidence_fingerprint,
      quantity: source_item.quantity,
      status: "in_progress",
      started_by_actor_id: actor.id,
      started_at: occurred_at + 2.minutes,
      created_at: occurred_at + 1.minute,
      updated_at: occurred_at + 2.minutes
    )
    cancellation_case = Orders::Infrastructure::Persistence::OrderCancellationCaseRecord.create!(
      id: SecureRandom.uuid,
      organization_id: organization.id,
      branch_id: branch.id,
      order_id: order.id,
      status: "awaiting_owner",
      order_status_snapshot: "confirmed",
      payment_state_snapshot: "paid",
      preparation_state_snapshot: "in_progress",
      refund_required_amount: 40_000,
      currency_code: "VND",
      reason: "Customer cancellation during restore rehearsal",
      requested_by_actor_id: actor.id,
      request_idempotency_key: "stage-b-restore-cancellation-request",
      requested_at: occurred_at + 3.minutes,
      created_at: occurred_at + 3.minutes,
      updated_at: occurred_at + 3.minutes
    )
    order.update!(status: "cancelled", updated_at: occurred_at + 4.minutes)
    cancellation_case.update!(
      status: "executed",
      approved_by_actor_id: actor.id,
      executed_by_actor_id: actor.id,
      approval_idempotency_key: "stage-b-restore-cancellation-approval",
      approved_at: occurred_at + 4.minutes,
      executed_at: occurred_at + 4.minutes,
      updated_at: occurred_at + 4.minutes
    )
    Preparation::Infrastructure::Persistence::CancellationFenceRecord.create!(
      organization_id: organization.id,
      branch_id: branch.id,
      order_id: order.id,
      order_cancellation_case_id: cancellation_case.id,
      fenced_at: occurred_at + 4.minutes,
      created_at: occurred_at + 4.minutes
    )
    Preparation::Infrastructure::Persistence::CancellationConsequenceRecord.create!(
      organization_id: organization.id,
      branch_id: branch.id,
      order_id: order.id,
      order_cancellation_case_id: cancellation_case.id,
      preparation_ticket_id: ticket.id,
      preparation_item_id: preparation_item.id,
      consequence_type: "waste",
      source_status: "in_progress",
      recorded_by_actor_id: actor.id,
      recorded_at: occurred_at + 4.minutes,
      created_at: occurred_at + 4.minutes
    )
    remake = Preparation::Infrastructure::Persistence::RemakeRecord.create!(
      id: SecureRandom.uuid,
      organization_id: organization.id,
      branch_id: branch.id,
      order_id: order.id,
      order_cancellation_case_id: cancellation_case.id,
      original_preparation_item_id: preparation_item.id,
      status: "completed",
      reason: "Replace drink affected by operational cancellation",
      requested_by_actor_id: actor.id,
      approved_by_actor_id: actor.id,
      queued_by_actor_id: actor.id,
      completed_by_actor_id: actor.id,
      request_idempotency_key: "stage-b-restore-remake-request",
      approval_idempotency_key: "stage-b-restore-remake-approval",
      queue_idempotency_key: "stage-b-restore-remake-queue",
      completion_idempotency_key: "stage-b-restore-remake-complete",
      requested_at: occurred_at + 5.minutes,
      approved_at: occurred_at + 6.minutes,
      queued_at: occurred_at + 7.minutes,
      completed_at: occurred_at + 8.minutes,
      created_at: occurred_at + 5.minutes,
      updated_at: occurred_at + 8.minutes
    )
    refund_history = create_refund_history!(
      organization:, branch:, actor: refund_executor, executor: actor,
      order:, payment:, amount: 40_000,
      method: "cash_manual", key: "restore-cancelled-refund", occurred_at:
    )
    payment.update!(funding_status: "fully_refunded", refunded_amount: 40_000)
    cancellation_case.update!(
      status: "closed",
      closed_by_actor_id: actor.id,
      closure_idempotency_key: "stage-b-restore-cancellation-closure",
      closed_at: occurred_at + 9.minutes,
      updated_at: occurred_at + 9.minutes
    )
    event = Orders::Infrastructure::Persistence::OrderOperationalCaseEventRecord.create!(
      organization_id: organization.id,
      branch_id: branch.id,
      order_cancellation_case_id: cancellation_case.id,
      event_type: "closed",
      actor_id: actor.id,
      idempotency_key: "stage-b-restore-cancellation-event",
      metadata: { "order_id" => order.id, "remake_id" => remake.id },
      occurred_at: occurred_at + 9.minutes,
      created_at: occurred_at + 9.minutes
    )

    settlement.merge(
      dispatch:, ticket:, preparation_item:, cancellation_case:, remake:, event:,
      refund: refund_history.fetch(:refund),
      refund_execution: refund_history.fetch(:execution)
    )
  end

  def create_confirmed_order!(branch:, actor:, amount:, key:, occurred_at:)
    order = Orders::Infrastructure::Persistence::OrderRecord.create!(
      branch_id: branch.id,
      created_by_actor_id: actor.id,
      order_number: "AF-RESTORE-#{key.upcase}",
      channel: "takeaway",
      status: "confirmed",
      total_amount: amount,
      currency_code: "VND",
      creation_idempotency_key: "stage-b-restore-order-#{key}",
      creation_request_fingerprint: Digest::SHA256.hexdigest("order-#{key}"),
      confirmation_idempotency_key: "stage-b-restore-confirm-#{key}",
      confirmation_request_fingerprint: Digest::SHA256.hexdigest("confirm-#{key}"),
      confirmed_at: occurred_at - 1.minute,
      payment_expires_at: occurred_at + 10.minutes,
      created_at: occurred_at - 5.minutes,
      updated_at: occurred_at
    )
    item = Orders::Infrastructure::Persistence::OrderItemRecord.create!(
      order_id: order.id,
      category_id: SecureRandom.uuid,
      category_name_snapshot: "Coffee",
      product_id: SecureRandom.uuid,
      product_name_snapshot: "Restore Rehearsal Drink",
      variant_id: SecureRandom.uuid,
      variant_name_snapshot: "Regular",
      modifier_snapshot: [],
      price_version_id: SecureRandom.uuid,
      publication_decision_reference: SecureRandom.uuid,
      unit_price_amount: amount,
      quantity: 1,
      line_total_amount: amount,
      currency_code: "VND",
      menu_revision: 1,
      quote_evaluated_at: occurred_at - 5.minutes,
      quote_accepted_at: occurred_at - 5.minutes,
      quote_evidence_fingerprint: Digest::SHA256.hexdigest("quote-#{key}"),
      confirmed_at: occurred_at - 1.minute,
      created_at: occurred_at - 5.minutes,
      updated_at: occurred_at
    )
    [ order, item ]
  end

  def create_cash_history!(
    organization:, branch:, actor:, occurred_at:, receipt_attempts:, refund:, refund_execution:
  )
    drawer = CashManagement::Infrastructure::Persistence::CashDrawerRecord.create!(
      organization_id: organization.id,
      branch_id: branch.id,
      code: "SHARED",
      currency_code: "VND",
      status: "active",
      created_at: occurred_at - 2.hours,
      updated_at: occurred_at - 2.hours
    )
    cash_session = CashManagement::Infrastructure::Persistence::CashSessionRecord.create!(
      organization_id: organization.id,
      branch_id: branch.id,
      cash_drawer_id: drawer.id,
      operating_day: Date.new(2026, 12, 12),
      sequence: 1,
      status: "closed",
      custodian_actor_id: actor.id,
      opening_expected_amount: 2_000_000,
      opening_counted_amount: 2_000_000,
      closing_expected_amount: 2_050_000,
      closing_counted_amount: 2_050_000,
      variance_amount: 0,
      opened_at: occurred_at - 2.hours,
      counted_at: occurred_at + 5.hours,
      closed_by_actor_id: actor.id,
      closed_at: occurred_at + 5.hours,
      open_idempotency_key: "stage-b-restore-cash-open",
      close_idempotency_key: "stage-b-restore-cash-close",
      created_at: occurred_at - 2.hours,
      updated_at: occurred_at + 5.hours
    )
    CashManagement::Infrastructure::Persistence::CashCountRecord.create!(
      cash_session_id: cash_session.id,
      organization_id: organization.id,
      branch_id: branch.id,
      count_type: "opening",
      expected_amount: 2_000_000,
      actual_amount: 2_000_000,
      variance_amount: 0,
      actor_id: actor.id,
      idempotency_key: "stage-b-restore-cash-opening-count",
      counted_at: occurred_at - 2.hours,
      created_at: occurred_at - 2.hours
    )
    CashManagement::Infrastructure::Persistence::CashCountRecord.create!(
      cash_session_id: cash_session.id,
      organization_id: organization.id,
      branch_id: branch.id,
      count_type: "closing",
      expected_amount: 2_050_000,
      actual_amount: 2_050_000,
      variance_amount: 0,
      actor_id: actor.id,
      idempotency_key: "stage-b-restore-cash-closing-count",
      counted_at: occurred_at + 5.hours,
      created_at: occurred_at + 5.hours
    )
    receipt_movements = receipt_attempts.map.with_index do |attempt, index|
      CashManagement::Infrastructure::Persistence::CashMovementRecord.create!(
        organization_id: organization.id,
        branch_id: branch.id,
        cash_session_id: cash_session.id,
        movement_type: "customer_receipt",
        direction: 1,
        amount: attempt.confirmed_amount,
        currency_code: "VND",
        source_type: "payment_attempt",
        source_id: attempt.id,
        actor_id: actor.id,
        evidence_digest: Digest::SHA256.hexdigest("cash-receipt-#{index}"),
        occurred_at: occurred_at + index.minutes,
        created_at: occurred_at + index.minutes
      )
    end
    refund_movement = CashManagement::Infrastructure::Persistence::CashMovementRecord.create!(
      organization_id: organization.id,
      branch_id: branch.id,
      cash_session_id: cash_session.id,
      movement_type: "cash_refund",
      direction: -1,
      amount: refund.amount,
      currency_code: "VND",
      source_type: "refund_execution",
      source_id: refund_execution.id,
      actor_id: refund_execution.actor_id,
      evidence_digest: Digest::SHA256.hexdigest("cash-refund"),
      occurred_at: occurred_at + 12.minutes,
      created_at: occurred_at + 12.minutes
    )
    { drawer:, cash_session:, receipt_movements:, refund_movement: }
  end

  def create_daily_closing_revisions!(
    organization:, branch:, actor:, occurred_at:, cash:, bank:, bank_refund:,
    unmatched:, cancelled:, cash_history:
  )
    common = {
      organization_id: organization.id,
      branch_id: branch.id,
      operating_day: Date.new(2026, 12, 12),
      timezone_name: "Asia/Ho_Chi_Minh",
      cutoff_minutes: 0,
      window_start: occurred_at.beginning_of_day,
      window_end: occurred_at.beginning_of_day + 1.day,
      source_cutoff: occurred_at + 6.hours,
      blockers: [],
      prepared_by_actor_id: actor.id,
      finalized_by_actor_id: actor.id
    }
    final = Reporting::Infrastructure::Persistence::DailyClosingReportRecord.create!(
      **common,
      revision: 1,
      report_kind: "final",
      source_references: {
        "successful_payment_attempt_ids" => [ cash.fetch(:attempt).id, bank.fetch(:attempt).id ],
        "successful_refund_ids" => [ bank_refund.fetch(:refund).id ],
        "cash_session_ids" => [ cash_history.fetch(:cash_session).id ],
        "unmatched_evidence_ids" => [ unmatched.fetch(:evidence).id ]
      },
      source_counts: { "payments" => 2, "refunds" => 1, "unmatched_bank" => 1 },
      totals: {
        "gross_settled_sales" => 130_000,
        "successful_refunds" => 10_000,
        "net_settled_sales" => 120_000,
        "cash_receipts" => 50_000,
        "verified_bank_receipts" => 80_000
      },
      source_revision_digest: Digest::SHA256.hexdigest("stage-b-final-revision"),
      source_fingerprint: Digest::SHA256.hexdigest("stage-b-final-source"),
      idempotency_key: "stage-b-restore-daily-close-final",
      created_at: occurred_at + 6.hours
    )
    correction = Reporting::Infrastructure::Persistence::DailyClosingReportRecord.create!(
      **common,
      revision: 2,
      report_kind: "correction",
      supersedes_report_id: final.id,
      source_references: {
        "successful_payment_attempt_ids" => [
          cash.fetch(:attempt).id, bank.fetch(:attempt).id, cancelled.fetch(:attempt).id
        ],
        "successful_refund_ids" => [ bank_refund.fetch(:refund).id, cancelled.fetch(:refund).id ],
        "cash_session_ids" => [ cash_history.fetch(:cash_session).id ],
        "cancellation_case_ids" => [ cancelled.fetch(:cancellation_case).id ],
        "remake_ids" => [ cancelled.fetch(:remake).id ],
        "unmatched_evidence_ids" => [ unmatched.fetch(:evidence).id ]
      },
      source_counts: {
        "payments" => 3, "refunds" => 2, "cancellations" => 1,
        "remakes" => 1, "unmatched_bank" => 1
      },
      totals: {
        "gross_settled_sales" => 170_000,
        "successful_refunds" => 50_000,
        "net_settled_sales" => 120_000,
        "cash_receipts" => 90_000,
        "verified_bank_receipts" => 80_000,
        "cash_refund_payouts" => 40_000,
        "bank_refund_payouts" => 10_000,
        "drawer_closing_expected" => 2_050_000,
        "drawer_closing_actual" => 2_050_000,
        "drawer_variance" => 0
      },
      source_revision_digest: Digest::SHA256.hexdigest("stage-b-correction-revision"),
      source_fingerprint: Digest::SHA256.hexdigest("stage-b-correction-source"),
      idempotency_key: "stage-b-restore-daily-close-correction",
      created_at: occurred_at + 7.hours
    )
    { final:, correction: }
  end

  def create_audit_history!(branch:, actor:, occurred_at:, cash:, bank:, bank_refund:, cancelled:, closings:)
    [
      [ "cash_session.closed", cash.fetch(:attempt).id, "PaymentAttempt" ],
      [ "bank_transfer.verified", bank.fetch(:attempt).id, "PaymentAttempt" ],
      [ "refund.succeeded", bank_refund.fetch(:refund).id, "PaymentRefund" ],
      [ "order.cancelled", cancelled.fetch(:order).id, "Order" ],
      [ "preparation.remade", cancelled.fetch(:remake).id, "PreparationRemake" ],
      [ "daily_closing.corrected", closings.fetch(:correction).id, "DailyClosingReport" ]
    ].each_with_index do |(event_type, subject_id, subject_type), index|
      AuditEvent.create!(
        branch_id: branch.id,
        actor_type: "user",
        actor_id: actor.id,
        event_type: event_type,
        subject_type: subject_type,
        subject_id: subject_id,
        idempotency_key: "stage-b-restore-audit-#{index}",
        metadata: { "rehearsal" => "stage_b_backup_restore_v1" },
        occurred_at: occurred_at + index.minutes,
        created_at: occurred_at + index.minutes
      )
    end
  end

  def integrity_snapshot(database)
    {
      table_counts: SNAPSHOT_TABLES.to_h do |table|
        [ table, database.query_value("SELECT count(*) FROM public.#{table}").to_i ]
      end,
      table_hashes: SNAPSHOT_TABLES.to_h do |table|
        payload = database.query_value(<<~SQL)
          SELECT COALESCE(jsonb_agg(to_jsonb(rows) ORDER BY rows.id)::text, '[]')
          FROM public.#{table} AS rows
        SQL
        [ table, Digest::SHA256.hexdigest(payload) ]
      end,
      financial_control_totals: financial_control_totals(database)
    }
  end

  def financial_control_totals(database)
    {
      succeeded_receipts: database.query_value(<<~SQL).to_i,
        SELECT COALESCE(sum(confirmed_amount), 0)
        FROM payment_attempts
        WHERE status = 'succeeded'
      SQL
      successful_refunds: database.query_value(<<~SQL).to_i,
        SELECT COALESCE(sum(amount), 0)
        FROM payment_refunds
        WHERE status = 'succeeded'
      SQL
      signed_cash_movements: database.query_value(<<~SQL).to_i,
        SELECT COALESCE(sum(amount * direction), 0)
        FROM cash_movements
      SQL
      final_closing_net_sales: database.query_value(<<~SQL).to_i
        SELECT (totals ->> 'net_settled_sales')::bigint
        FROM daily_closing_reports
        ORDER BY revision DESC
        LIMIT 1
      SQL
    }
  end

  def orphan_counts(database)
    {
      cash_movement_session: database.query_value(<<~SQL).to_i,
        SELECT count(*) FROM cash_movements AS movements
        LEFT JOIN cash_sessions AS sessions ON sessions.id = movements.cash_session_id
        WHERE sessions.id IS NULL
      SQL
      attempt_payment_order: database.query_value(<<~SQL).to_i,
        SELECT count(*) FROM payment_attempts AS attempts
        LEFT JOIN payments ON payments.id = attempts.payment_id
        LEFT JOIN orders ON orders.id = payments.order_id
        WHERE payments.id IS NULL OR orders.id IS NULL
      SQL
      refund_payment_order: database.query_value(<<~SQL).to_i,
        SELECT count(*) FROM payment_refunds AS refunds
        LEFT JOIN payments ON payments.id = refunds.payment_id
        LEFT JOIN orders ON orders.id = refunds.order_id
        WHERE payments.id IS NULL OR orders.id IS NULL
      SQL
      remake_case_item: database.query_value(<<~SQL).to_i,
        SELECT count(*) FROM preparation_remakes AS remakes
        LEFT JOIN order_cancellation_cases AS cases
          ON cases.id = remakes.order_cancellation_case_id
        LEFT JOIN preparation_items AS items
          ON items.id = remakes.original_preparation_item_id
        WHERE cases.id IS NULL OR items.id IS NULL
      SQL
      closing_revision: database.query_value(<<~SQL).to_i
        SELECT count(*) FROM daily_closing_reports AS corrections
        LEFT JOIN daily_closing_reports AS prior ON prior.id = corrections.supersedes_report_id
        WHERE corrections.report_kind = 'correction' AND prior.id IS NULL
      SQL
    }
  end

  def unvalidated_foreign_keys(database)
    database.query_values(<<~SQL)
      SELECT conname
      FROM pg_constraint
      WHERE connamespace = 'public'::regnamespace
        AND contype = 'f'
        AND NOT convalidated
      ORDER BY conname
    SQL
  end

  def branch_scoped_counts(database, branch_id)
    BRANCH_SCOPED_TABLES.to_h do |table|
      [
        table,
        database.query_value(
          "SELECT count(*) FROM public.#{table} WHERE branch_id = " \
            "#{database_literal(branch_id)}::uuid"
        ).to_i
      ]
    end
  end

  def verify_immutable_history!(database, fixture)
    probes = [
      [ "cash_movements", fixture.fetch(:cash_movement_id), "amount = amount + 1" ],
      [ "order_operational_case_events", fixture.fetch(:cancellation_event_id), "event_type = 'changed'" ],
      [
        "payment_refund_execution_attempts", fixture.fetch(:refund_execution_attempt_id),
        "attempt_sequence = attempt_sequence + 1"
      ],
      [ "daily_closing_reports", fixture.fetch(:daily_closing_report_id), "revision = revision + 1" ]
    ]
    probes.each do |table, id, assignment|
      expect do
        database.execute(
          "UPDATE public.#{table} SET #{assignment} WHERE id = #{database_literal(id)}::uuid"
        )
      end.to raise_error(PG::Error, /immutable|cannot change|history/i)
    end
  end

  def verify_idempotency_survived!(database, fixture)
    expect do
      database.execute(<<~SQL)
        INSERT INTO payment_attempts (
          id, payment_id, method, status, requested_amount, confirmed_amount,
          currency_code, idempotency_key, confirmed_by_actor_id, confirmed_at,
          failure_code, created_at, updated_at
        )
        SELECT gen_random_uuid(), payment_id, method, status, requested_amount,
               confirmed_amount, currency_code, idempotency_key,
               confirmed_by_actor_id, confirmed_at, failure_code, created_at, updated_at
        FROM payment_attempts
        WHERE id = #{database_literal(fixture.fetch(:payment_attempt_id))}::uuid
      SQL
    end.to raise_error(PG::UniqueViolation)
  end

  def timed_command(*command)
    started_at = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    stdout, stderr, status = Open3.capture3(command_environment, *command)
    duration = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started_at
    [ CommandResult.new(stdout:, stderr:, status:), duration ]
  end

  CommandResult = Data.define(:stdout, :stderr, :status)

  def command_environment
    configuration = ActiveRecord::Base.connection_db_config.configuration_hash
    {
      "PGHOST" => configuration.fetch(:host).to_s,
      "PGPORT" => configuration.fetch(:port).to_s,
      "PGUSER" => configuration.fetch(:username).to_s,
      "PGPASSWORD" => configuration.fetch(:password).to_s
    }
  end

  def database_literal(value)
    ActiveRecord::Base.connection.quote(value.to_s)
  end

  def redact_temporary_path(command, archive)
    command.map { |argument| argument == archive ? "<temporary-archive>" : argument }
  end

  def milliseconds(duration)
    (duration * 1000).round(2)
  end
end
