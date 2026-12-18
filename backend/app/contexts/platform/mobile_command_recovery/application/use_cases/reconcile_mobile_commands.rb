module Platform
  module MobileCommandRecovery
    module Application
      module UseCases
        class ReconcileMobileCommands
          MAXIMUM_COMMANDS = 50
          OPERATION_RESOLVERS = {
            "order.create" => [ :orders, "branch" ],
            "order.item.add" => [ :orders, "order" ],
            "order.item.quantity.change" => [ :orders, "order_item" ],
            "order.item.remove" => [ :orders, "order_item" ],
            "order.reprice" => [ :orders, "order" ],
            "order.table_reference.change" => [ :orders, "order" ],
            "order.confirm" => [ :orders, "order" ],
            "payment.cash.confirm" => [ :payments, "order" ],
            "payment.evidence.customer_claim" => [ :payments, "order" ],
            "payment.evidence.bank_observation" => [ :payments, "order" ],
            "payment.reconciliation.approve" => [ :payments, "payment_reconciliation_case" ],
            "payment.reconciliation.reject" => [ :payments, "payment_reconciliation_case" ],
            "payment.reconciliation.reopen" => [ :payments, "payment_reconciliation_case" ],
            "payment.refund.request" => [ :payments, "order" ],
            "payment.refund.approve" => [ :payments, "payment_refund" ],
            "payment.refund.execute" => [ :payments, "payment_refund" ],
            "payment.refund.fail" => [ :payments, "payment_refund" ],
            "order.cancellation.request" => [ :orders, "order" ],
            "cash.session.open" => [ :cash_management, "branch" ],
            "cash.session.count" => [ :cash_management, "cash_session" ],
            "preparation.item.start" => [ :preparation, "preparation_item" ],
            "preparation.item.complete" => [ :preparation, "preparation_item" ],
            "preparation.ticket.complete" => [ :preparation, "preparation_ticket" ],
            "preparation.handoff.ready" => [ :preparation, "preparation_ticket" ],
            "preparation.handoff.complete" => [ :preparation, "preparation_handoff" ],
            "catalog.availability.change" => [ :catalog, "variant" ],
            "customer.register" => [ :customers, "customer_registration" ],
            "print_job.create" => [ :operations, "print_source" ],
            "print_job.reprint.create" => [ :operations, "print_source" ],
            "print_job.submit_to_system_dialog" => [ :operations, "print_job" ],
            "print_job.failed" => [ :operations, "print_job" ],
            "print_job.unknown" => [ :operations, "print_job" ],
            "print_job.interrupted.mark_unknown" => [ :operations, "print_job" ]
          }.freeze
          TARGET_CONTRACTS = {
            "order.create" => { kind: "branch", ids: %w[branch_id] },
            "order.item.add" => { kind: "order", ids: %w[order_id] },
            "order.item.quantity.change" => { kind: "order_item", ids: %w[order_id item_id] },
            "order.item.remove" => { kind: "order_item", ids: %w[order_id item_id] },
            "order.reprice" => { kind: "order", ids: %w[order_id] },
            "order.table_reference.change" => { kind: "order", ids: %w[order_id] },
            "order.confirm" => { kind: "order", ids: %w[order_id] },
            "payment.cash.confirm" => { kind: "order", ids: %w[order_id] },
            "payment.evidence.customer_claim" => { kind: "order", ids: %w[order_id] },
            "payment.evidence.bank_observation" => { kind: "order", ids: %w[order_id] },
            "payment.reconciliation.approve" => {
              kind: "payment_reconciliation_case", ids: %w[order_id case_id]
            },
            "payment.reconciliation.reject" => {
              kind: "payment_reconciliation_case", ids: %w[order_id case_id]
            },
            "payment.reconciliation.reopen" => {
              kind: "payment_reconciliation_case", ids: %w[order_id case_id]
            },
            "payment.refund.request" => { kind: "order", ids: %w[order_id] },
            "payment.refund.approve" => { kind: "payment_refund", ids: %w[order_id refund_id] },
            "payment.refund.execute" => { kind: "payment_refund", ids: %w[order_id refund_id] },
            "payment.refund.fail" => { kind: "payment_refund", ids: %w[order_id refund_id] },
            "order.cancellation.request" => { kind: "order", ids: %w[order_id] },
            "cash.session.open" => { kind: "branch", ids: %w[branch_id] },
            "cash.session.count" => { kind: "cash_session", ids: %w[cash_session_id] },
            "preparation.item.start" => { kind: "preparation_item", ids: %w[ticket_id item_id] },
            "preparation.item.complete" => { kind: "preparation_item", ids: %w[ticket_id item_id] },
            "preparation.ticket.complete" => { kind: "preparation_ticket", ids: %w[ticket_id] },
            "preparation.handoff.ready" => { kind: "preparation_ticket", ids: %w[ticket_id] },
            "preparation.handoff.complete" => { kind: "preparation_handoff", ids: %w[handoff_id] },
            "catalog.availability.change" => { kind: "variant", ids: %w[variant_id] },
            "customer.register" => { kind: "customer_registration", ids: %w[branch_id] },
            "print_job.create" => {
              kind: "print_source", ids: %w[source_id], values: { "source_kind" => %w[customer_receipt preparation_ticket] }
            },
            "print_job.reprint.create" => {
              kind: "print_source", ids: %w[source_id original_print_job_id],
              values: { "source_kind" => %w[customer_receipt preparation_ticket] }
            },
            "print_job.submit_to_system_dialog" => { kind: "print_job", ids: %w[print_job_id] },
            "print_job.failed" => { kind: "print_job", ids: %w[print_job_id] },
            "print_job.unknown" => { kind: "print_job", ids: %w[print_job_id] },
            "print_job.interrupted.mark_unknown" => { kind: "print_job", ids: %w[print_job_id] }
          }.freeze
          UUID_PATTERN = /\A[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}\z/i
          INTENT_ID_PATTERN = /\A[A-Za-z0-9][A-Za-z0-9._:-]{0,99}\z/

          def initialize(lookups:)
            @lookups = OPERATION_RESOLVERS.values.map(&:first).uniq.to_h do |name|
              [ name, lookups.fetch(name) ]
            end
          end

          def call(commands:, brand_id:, branch_id:, actor_id:)
            validate_batch!(commands)
            commands.map do |command|
              operation = command.fetch("operation")
              resolver_name, target_kind = OPERATION_RESOLVERS.fetch(operation)
              target = command.fetch("target")
              validate_command!(command, operation:, target_kind:, branch_id:)
              receipt = @lookups.fetch(resolver_name).call(
                operation:,
                brand_id:,
                branch_id:,
                actor_id:,
                target:,
                idempotency_key: command.fetch("idempotency_key")
              )
              if receipt&.fetch(:outcome, "committed") == "failed"
                Contracts::ReconciliationResult.failed(command.fetch("intent_id"), receipt)
              elsif receipt
                Contracts::ReconciliationResult.committed(command.fetch("intent_id"), receipt)
              else
                Contracts::ReconciliationResult.unknown(command.fetch("intent_id"))
              end
            end
          rescue KeyError, TypeError
            raise Errors::InvalidRequest, "Mobile command reconciliation request is invalid"
          end

          private

          def validate_batch!(commands)
            unless commands.is_a?(Array) && commands.length.between?(1, MAXIMUM_COMMANDS) &&
                commands.all? { |command| command.is_a?(Hash) }
              raise Errors::InvalidRequest, "Mobile command reconciliation batch is invalid"
            end
          end

          def validate_command!(command, operation:, target_kind:, branch_id:)
            unless command.keys.sort == %w[idempotency_key intent_id operation target] &&
                command.fetch("intent_id").is_a?(String) && command.fetch("intent_id").match?(INTENT_ID_PATTERN) &&
                command.fetch("idempotency_key").is_a?(String) && command.fetch("idempotency_key").length.between?(16, 200) &&
                command.fetch("idempotency_key").match?(/\A[!-~]+\z/)
              raise Errors::InvalidRequest, "Mobile command reconciliation command is invalid"
            end

            validate_target!(command.fetch("target"), operation:, target_kind:, branch_id:)
          end

          def validate_target!(target, operation:, target_kind:, branch_id:)
            contract = TARGET_CONTRACTS.fetch(operation)
            value_keys = contract.fetch(:values, {}).keys
            expected_keys = [ "kind", *contract.fetch(:ids), *value_keys ].sort
            valid = target.is_a?(Hash) && target.keys.sort == expected_keys &&
              target["kind"] == target_kind && target["kind"] == contract.fetch(:kind) &&
              contract.fetch(:ids).all? { |key| target[key].is_a?(String) && target[key].match?(UUID_PATTERN) } &&
              contract.fetch(:values, {}).all? { |key, allowed| allowed.include?(target[key]) }
            valid &&= target["branch_id"] == branch_id if target.key?("branch_id")
            raise Errors::InvalidRequest, "Mobile command reconciliation target is invalid" unless valid
          end
        end
      end
    end
  end
end
