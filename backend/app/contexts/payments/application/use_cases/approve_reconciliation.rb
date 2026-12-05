module Payments
  module Application
    module UseCases
      class ApproveReconciliation
        Result = Data.define(:reconciliation_case, :settlement, :replayed)

        def initialize(reconciliation_repository:, audit_log:, settlement_gateway:, unit_of_work:, clock:)
          @reconciliation_repository = reconciliation_repository
          @audit_log = audit_log
          @settlement_gateway = settlement_gateway
          @unit_of_work = unit_of_work
          @clock = clock
        end

        def call(
          case_id:, order_id:, idempotency_key:, authorization:, session_secret:
        )
          validate!(idempotency_key, authorization)
          result = nil
          unit_of_work.call do |transaction|
            now = clock.call
            decision = reconciliation_repository.approve(
              transaction: transaction,
              case_id: case_id,
              organization_id: authorization.organization_id,
              branch_id: authorization.branch_id,
              order_id: order_id,
              authorization: authorization,
              idempotency_key: idempotency_key,
              session_secret: session_secret,
              now: now
            )
            reconciliation_case = decision.reconciliation_case
            unless decision.replayed || decision.audit_recorded
              audit_log.case_approved(
                transaction: transaction,
                reconciliation_case: reconciliation_case,
                authorization: authorization,
                idempotency_key: idempotency_key,
                before_state: {
                  "status" => "open",
                  "classification" => reconciliation_case.classification,
                  "evidence_id" => reconciliation_case.evidence.id
                },
                now: now
              )
            end
            settlement = settlement_gateway.confirm(
              transaction: transaction,
              reconciliation_case: reconciliation_case,
              authorization: authorization,
              idempotency_key: idempotency_key,
              session_secret: session_secret,
              clock: -> { now }
            )
            result = Result.new(
              reconciliation_case: reconciliation_case,
              settlement: settlement,
              replayed: decision.replayed && settlement.replayed
            )
          end
          result
        rescue Application::Ports::ReconciliationRepository::NotFound
          raise Domain::Errors::RuleViolation.new(
            "resource_not_found", "Reconciliation Case was not found"
          )
        end

        private

        attr_reader :reconciliation_repository, :audit_log, :settlement_gateway,
          :unit_of_work, :clock

        def validate!(idempotency_key, authorization)
          return if Contracts::FinancialOperationAuthorization.trusted?(authorization) &&
            authorization.capability == "pos.payments.reconciliation.approve" &&
            idempotency_key.is_a?(String) && idempotency_key.length.between?(16, 200)

          raise Domain::Errors::RuleViolation.new(
            "forbidden", "Reconciliation approval is not authorized"
          )
        end
      end
    end
  end
end
