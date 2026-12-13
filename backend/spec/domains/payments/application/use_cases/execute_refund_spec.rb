require "rails_helper"

RSpec.describe Payments::Application::UseCases::ExecuteRefund do
  Port = Payments::Application::Ports::RefundRepository

  class RefundUnitOfWork
    def call(&block) = block.call(:transaction)
  end

  class RefundExecutionGateway
    def decide(**) = :succeeded
  end

  class RefundAuditLog
    def execution_recorded(**); end
  end

  class RecordingRefundLoyaltyGateway
    attr_reader :reversal

    def record_refund_reversal(**attributes) = @reversal = attributes
    def record_earning(**) = raise("earning route was not expected")
  end

  class RefundRepository
    def initialize(before:, result:)
      @before = before
      @result = result
    end

    def find_for_execution(**) = @before
    def record_execution(**) = @result
  end

  it "records a Loyalty reversal only after a new successful Refund execution" do
    now = Time.utc(2026, 12, 14, 3, 0, 0)
    authorization = financial_authorization(now)
    before = refund(status: "approved", attempts: [])
    attempt = Port::ExecutionAttempt.new(
      id: SecureRandom.uuid, attempt_sequence: 1, outcome: "succeeded",
      refund_method: "bank_manual", evidence_digest: "e" * 64,
      external_reference_digest: "r" * 64, failure_code: nil,
      actor_id: authorization.actor_id, executed_at: now
    )
    succeeded = refund(status: "succeeded", attempts: [ attempt ], succeeded_at: now)
    result = Port::Result.new(refund: succeeded, replayed: false, audit_recorded: false)
    loyalty = RecordingRefundLoyaltyGateway.new

    returned = described_class.new(
      refund_repository: RefundRepository.new(before: before, result: result),
      execution_gateway: RefundExecutionGateway.new,
      audit_log: RefundAuditLog.new,
      unit_of_work: RefundUnitOfWork.new,
      loyalty_gateway: loyalty,
      clock: -> { now }
    ).call(
      refund_id: succeeded.id, order_id: succeeded.order_id,
      idempotency_key: "stage-e-refund-execution-0001", authorization: authorization,
      session_secret: "synthetic-session-secret", evidence_digest: "e" * 64
    )

    expect(returned).to equal(result)
    expect(loyalty.reversal).to include(
      transaction: :transaction, refund: succeeded,
      actor_id: authorization.actor_id, occurred_at: now
    )
  end

  private

  def refund(status:, attempts:, succeeded_at: nil)
    Port::Refund.new(
      id: SecureRandom.uuid, organization_id: SecureRandom.uuid,
      branch_id: SecureRandom.uuid, order_id: SecureRandom.uuid,
      payment_id: SecureRandom.uuid, amount: 50_000, currency_code: "VND",
      refund_method: "bank_manual", status: status,
      requested_by_actor_id: SecureRandom.uuid, requested_at: 1.hour.ago,
      approved_at: 30.minutes.ago, succeeded_at: succeeded_at,
      latest_failure_code: nil, execution_attempts: attempts
    )
  end

  def financial_authorization(now)
    Payments::Application::Contracts::FinancialOperationAuthorization.__send__(
      :issue,
      actor_id: SecureRandom.uuid, organization_id: SecureRandom.uuid,
      branch_id: SecureRandom.uuid, session_id: SecureRandom.uuid,
      correlation_id: SecureRandom.uuid, capability: "pos.payments.refund.execute",
      authority_kind: :owner, role_assignment_reference: SecureRandom.uuid,
      employee_reference: nil, assurance_reference: SecureRandom.uuid,
      authorized_at: now
    )
  end
end
