require "digest"

module Payments
  module Application
    module UseCases
      class DecideReconciliation
        def initialize(reconciliation_repository:, audit_log:, unit_of_work:, clock:)
          @reconciliation_repository = reconciliation_repository
          @audit_log = audit_log
          @unit_of_work = unit_of_work
          @clock = clock
        end

        def call(
          decision:, reason_code:, case_id:, order_id:, idempotency_key:, authorization:,
          session_secret:
        )
          validate!(decision:, reason_code:, idempotency_key:, authorization:)
          result = nil
          unit_of_work.call do |transaction|
            now = clock.call
            reason_digest = Digest::SHA256.hexdigest(reason_code)
            result = reconciliation_repository.decide(
              transaction: transaction,
              decision: decision,
              reason_digest: reason_digest,
              case_id: case_id,
              organization_id: authorization.organization_id,
              branch_id: authorization.branch_id,
              order_id: order_id,
              authorization: authorization,
              idempotency_key: idempotency_key,
              session_secret: session_secret,
              now: now
            )
            append_audit(
              transaction: transaction,
              result: result,
              decision: decision,
              reason_digest: reason_digest,
              authorization: authorization,
              idempotency_key: idempotency_key,
              now: now
            ) unless result.replayed || result.audit_recorded
          end
          result
        rescue Application::Ports::ReconciliationRepository::NotFound
          raise Domain::Errors::RuleViolation.new(
            "resource_not_found", "Reconciliation Case was not found"
          )
        end

        private

        attr_reader :reconciliation_repository, :audit_log, :unit_of_work, :clock

        def validate!(decision:, reason_code:, idempotency_key:, authorization:)
          valid = Contracts::FinancialOperationAuthorization.trusted?(authorization) &&
            authorization.capability == "pos.payments.reconciliation.approve" &&
            Domain::Policies::ReconciliationPolicy.valid_decision_reason?(
              decision: decision, reason_code: reason_code
            ) && idempotency_key.is_a?(String) && idempotency_key.length.between?(16, 200)
          return if valid

          raise Domain::Errors::RuleViolation.new(
            "invalid_reconciliation_decision", "Reconciliation decision is invalid"
          )
        end

        def append_audit(
          transaction:, result:, decision:, reason_digest:, authorization:, idempotency_key:, now:
        )
          reconciliation_case = result.reconciliation_case
          previous_status = decision == "rejected" ? "open" : "rejected"
          audit_log.public_send(
            decision == "rejected" ? :case_rejected : :case_reopened,
            transaction: transaction,
            reconciliation_case: reconciliation_case,
            authorization: authorization,
            idempotency_key: idempotency_key,
            before_state: {
              "status" => previous_status,
              "classification" => reconciliation_case.classification,
              "evidence_id" => reconciliation_case.evidence.id
            },
            reason_digest: reason_digest,
            now: now
          )
        end
      end
    end
  end
end
