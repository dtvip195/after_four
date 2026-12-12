module Payments
  module Application
    module Queries
      class RecoverPaymentOperations
        ACTIVITY_PAGE_LIMIT = Contracts::PaymentActivityPageRequest::MAX_LIMIT
        RECONCILIATION_TYPES = %w[
          payment_reconciliation_evidence payment_reconciliation_decision
        ].freeze
        REFUND_TYPES = %w[
          payment_refund_requested payment_refund_approval payment_refund_execution
        ].freeze

        def initialize(reader:, clock:)
          @reader = reader
          @clock = clock
        end

        def call(order_id:, authorization:, session_secret:)
          validate!(order_id, authorization, session_secret)
          facts = recovery_facts(
            order_id: order_id,
            authorization: authorization,
            session_secret: session_secret
          )
          activity_keys = facts.map { |fact| [ fact.activity_type, fact.id ] }
          fail_closed!("Payment recovery evidence is inconsistent") if
            activity_keys.uniq.length != activity_keys.length
          Contracts::PaymentRecoverySnapshot.new(
            order_id: order_id,
            recovered_at: clock.call,
            reconciliation_cases: reconciliation_cases(facts).freeze,
            refunds: refunds(facts, authorization).freeze
          )
        end

        private

        attr_reader :reader, :clock

        def recovery_facts(order_id:, authorization:, session_secret:)
          cursor = nil
          facts = []
          query = ListPaymentActivity.new(reader: reader)
          loop do
            page = query.call(
              order_id: order_id,
              page_request: Contracts::PaymentActivityPageRequest.new(
                cursor: cursor,
                limit: ACTIVITY_PAGE_LIMIT
              ),
              authorization: authorization,
              session_secret: session_secret
            )
            facts.concat(page.activities.select { |fact| recovery_activity?(fact) })
            break unless page.next_cursor

            fail_closed!("Payment recovery evidence is inconsistent") if
              cursor_key(page.next_cursor) == cursor_key(cursor)
            cursor = page.next_cursor
          end
          facts
        end

        def recovery_activity?(fact)
          RECONCILIATION_TYPES.include?(fact.activity_type) ||
            REFUND_TYPES.include?(fact.activity_type)
        end

        def cursor_key(cursor)
          return nil unless cursor

          [ cursor.occurred_at, cursor.activity_type, cursor.id ]
        end

        def validate!(order_id, authorization, session_secret)
          valid = order_id.is_a?(String) &&
            Domain::Aggregates::Payment::UUID_FORMAT.match?(order_id) &&
            Contracts::FinancialOperationAuthorization.trusted?(authorization) &&
            authorization.capability == "pos.payments.review.read" &&
            session_secret.is_a?(String) && !session_secret.empty?
          return if valid

          raise Domain::Errors::RuleViolation.new(
            "forbidden", "Payment recovery is not authorized"
          )
        end

        def reconciliation_cases(facts)
          relevant = facts.select { |fact| RECONCILIATION_TYPES.include?(fact.activity_type) }
          evidence = relevant.select do |fact|
            fact.activity_type == "payment_reconciliation_evidence"
          end
          decisions = relevant.select do |fact|
            fact.activity_type == "payment_reconciliation_decision"
          end.group_by(&:related_id)
          known_ids = evidence.map(&:related_id)
          fail_closed!("Payment recovery evidence is inconsistent") if
            evidence.any? { |fact| invalid_reconciliation_evidence?(fact) } ||
              known_ids.uniq.length != known_ids.length ||
              decisions.keys.any? { |id| !known_ids.include?(id) }

          evidence.map do |fact|
            case_decisions = decisions.fetch(fact.related_id, []).sort_by(&:occurred_at).reverse
            validate_reconciliation_history!(fact, case_decisions)
            status = reconciliation_status(case_decisions.first&.status)
            Contracts::ReconciliationCaseRecovery.new(
              id: fact.related_id,
              status: status,
              classification: fact.status,
              evidence: reconciliation_evidence(fact),
              decisions: case_decisions.map { |decision| reconciliation_decision(decision) }.freeze,
              available_actions: reconciliation_actions(status, fact.status, fact.method).freeze,
              intervention_required: status == "open" || status == "rejected"
            )
          end.sort_by { |item| item.evidence.recorded_at }.reverse
        end

        def refunds(facts, authorization)
          relevant = facts.select { |fact| REFUND_TYPES.include?(fact.activity_type) }
          requests = relevant.select { |fact| fact.activity_type == "payment_refund_requested" }
          approvals = relevant.select do |fact|
            fact.activity_type == "payment_refund_approval"
          end.group_by(&:related_id)
          executions = relevant.select do |fact|
            fact.activity_type == "payment_refund_execution"
          end.group_by(&:related_id)
          known_ids = requests.map(&:related_id)
          invalid = requests.any? { |fact| invalid_refund_request?(fact) } ||
            known_ids.uniq.length != known_ids.length ||
            (approvals.keys + executions.keys).any? { |id| !known_ids.include?(id) } ||
            approvals.values.any? { |items| items.length > 1 }
          fail_closed!("Payment recovery evidence is inconsistent") if invalid

          requests.map do |request|
            approval = approvals.fetch(request.related_id, []).first
            attempts = executions.fetch(request.related_id, []).sort_by(&:occurred_at).reverse
            validate_refund_history!(request, approval, attempts)
            status = refund_status(approval, attempts.first)
            Contracts::RefundRecovery.new(
              id: request.related_id,
              requested_at: request.occurred_at,
              requested_by_actor_id: request.actor_id,
              amount: request.amount,
              currency_code: request.currency_code,
              method: request.method,
              status: status,
              approved_at: approval&.occurred_at,
              approved_by_actor_id: approval&.actor_id,
              execution_attempts: attempts.map { |attempt| refund_execution(attempt) }.freeze,
              latest_failure_code: attempts.first&.failure_code,
              available_actions: refund_actions(status, authorization).freeze,
              intervention_required: %w[requested approved failed].include?(status)
            )
          end.sort_by(&:requested_at).reverse
        end

        def reconciliation_evidence(fact)
          Contracts::PaymentRecoveryEvidence.new(
            id: fact.id,
            recorded_at: fact.occurred_at,
            source_type: fact.method,
            classification: fact.status,
            amount: fact.amount,
            currency_code: fact.currency_code,
            actor_id: fact.actor_id
          )
        end

        def reconciliation_decision(fact)
          unless %w[approved rejected reopened].include?(fact.status) && valid_actor?(fact.actor_id)
            fail_closed!("Payment recovery evidence is inconsistent")
          end
          Contracts::PaymentRecoveryDecision.new(
            id: fact.id,
            decided_at: fact.occurred_at,
            outcome: fact.status,
            actor_id: fact.actor_id
          )
        end

        def refund_execution(fact)
          unless %w[pending failed succeeded].include?(fact.status) && valid_actor?(fact.actor_id)
            fail_closed!("Payment recovery evidence is inconsistent")
          end
          Contracts::RefundExecutionRecovery.new(
            id: fact.id,
            executed_at: fact.occurred_at,
            outcome: fact.status,
            method: fact.method,
            failure_code: fact.failure_code,
            actor_id: fact.actor_id
          )
        end

        def reconciliation_status(decision)
          return "open" if decision.nil? || decision == "reopened"
          return decision if %w[approved rejected].include?(decision)

          fail_closed!("Payment recovery evidence is inconsistent")
        end

        def reconciliation_actions(status, classification, source_type)
          return [ "reopen" ] if status == "rejected"
          return [] if status == "approved"
          return [ "approve", "reject" ] if
            classification == "exact" && source_type == "bank_observation"

          [ "reject" ]
        end

        def refund_status(approval, latest_execution)
          return "requested" unless approval
          return "approved" unless latest_execution
          return "execution_pending" if latest_execution.status == "pending"
          return latest_execution.status if %w[failed succeeded].include?(latest_execution.status)

          fail_closed!("Payment recovery evidence is inconsistent")
        end

        def refund_actions(status, authorization)
          return [ "approve" ] if status == "requested" && authorization.authority_kind == :owner
          return [ "execute" ] if %w[approved execution_pending failed].include?(status)

          []
        end

        def invalid_related_id?(value)
          !value.is_a?(String) || !Domain::Aggregates::Payment::UUID_FORMAT.match?(value)
        end

        def invalid_reconciliation_evidence?(fact)
          invalid_related_id?(fact.related_id) ||
            !%w[customer_claim bank_observation].include?(fact.method) ||
            !Domain::Policies::ReconciliationPolicy::CLASSIFICATIONS.include?(fact.status) ||
            !valid_actor?(fact.actor_id) || !valid_money?(fact)
        end

        def invalid_refund_request?(fact)
          invalid_related_id?(fact.related_id) || fact.id != fact.related_id ||
            fact.status != "requested" ||
            !Domain::Policies::RefundPolicy::METHODS.include?(fact.method) ||
            !valid_actor?(fact.actor_id) || !valid_money?(fact)
        end

        def validate_reconciliation_history!(evidence, decisions)
          state = "open"
          decisions.reverse_each do |decision|
            invalid = invalid_related_id?(decision.related_id) ||
              !valid_actor?(decision.actor_id) || decision.occurred_at < evidence.occurred_at
            next_state = case [ state, decision.status ]
            when [ "open", "approved" ] then "approved"
            when [ "open", "rejected" ] then "rejected"
            when [ "rejected", "reopened" ] then "open"
            end
            fail_closed!("Payment recovery evidence is inconsistent") if invalid || !next_state
            state = next_state
          end
        end

        def validate_refund_history!(request, approval, attempts)
          if attempts.any? && !approval ||
              approval && (approval.status != "approved" || !valid_actor?(approval.actor_id) ||
                approval.occurred_at < request.occurred_at)
            fail_closed!("Payment recovery evidence is inconsistent")
          end
          state = approval ? "approved" : "requested"
          attempts.reverse_each do |attempt|
            invalid = !valid_actor?(attempt.actor_id) ||
              attempt.method != request.method || attempt.occurred_at < approval.occurred_at
            operation = "execution_#{attempt.status}"
            begin
              state = Domain::Policies::RefundPolicy.transition(status: state, operation: operation)
            rescue Domain::Errors::RuleViolation
              invalid = true
            end
            fail_closed!("Payment recovery evidence is inconsistent") if invalid
          end
        end

        def valid_actor?(value)
          value.is_a?(String) && Domain::Aggregates::Payment::UUID_FORMAT.match?(value)
        end

        def valid_money?(fact)
          fact.amount.is_a?(Integer) && fact.amount.positive? &&
            fact.currency_code.is_a?(String) && fact.currency_code.match?(/\A[A-Z]{3}\z/)
        end

        def fail_closed!(message, reason: "recovery_evidence_inconsistent")
          raise Domain::Errors::RuleViolation.new(
            "service_unavailable", message, details: { reason: reason }
          )
        end
      end
    end
  end
end
