module Payments
  module Application
    module UseCases
      class ConfirmSettlement
        include InputValidation
        Result = Data.define(
          :order,
          :payment,
          :payment_attempt,
          :preparation_dispatch,
          :review_case,
          :replayed
        )

        def initialize(
          order_gateway:,
          payment_repository:,
          preparation_gateway:,
          review_case_gateway:,
          audit_log:,
          unit_of_work:,
          settlement_transition_boundary:,
          id_generator:,
          clock:,
          cash_ledger: Application::Ports::CashLedger::Null.new,
          loyalty_gateway: Application::Ports::LoyaltyGateway::Null.new,
          dispatch_intake_notifier: nil
        )
          @order_gateway = order_gateway
          @payment_repository = payment_repository
          @preparation_gateway = preparation_gateway
          @review_case_gateway = review_case_gateway
          @audit_log = audit_log
          @unit_of_work = unit_of_work
          @settlement_transition_boundary = settlement_transition_boundary
          @id_generator = id_generator
          @clock = clock
          @cash_ledger = cash_ledger
          @loyalty_gateway = loyalty_gateway
          @dispatch_intake_notifier = dispatch_intake_notifier
        end

        def call(
          method:, order_id:, actor_id:, amount: nil, currency_code: nil, idempotency_key:,
          authorization: nil, session_secret: nil, settlement_reference: nil
        )
          validate_command_input!(method: method, actor_id: actor_id, idempotency_key: idempotency_key)
          result = nil
          deferred_error = nil
          unit_of_work.call do |transaction|
            order = order_gateway.lock(order_id)
            unless order.payment_settlement_eligible?
              raise DomainError.new("order_not_payable", "Order is not payable in its current state")
            end
            validate_authorization_scope!(authorization, method, order, actor_id) if authorization

            payment = payment_repository.lock_by_order_id(order.id.to_s)
            amount, currency_code = settlement_values(payment, method, amount, currency_code)
            attempt_id = id_generator.call
            transition = settlement_transition_boundary.open(
              transaction: transaction,
              authorization: authorization,
              method: method,
              order_id: order.id.to_s,
              payment_id: payment.id.to_s,
              attempt_id: attempt_id,
              amount: amount,
              currency_code: currency_code,
              idempotency_key: idempotency_key,
              session_secret: session_secret,
              settlement_reference: settlement_reference
            )
            if transition.replayed
              payment = payment_repository.lock_by_order_id(order.id.to_s)
            end
            decision_time = transition.decided_at || clock.call
            outcome = payment.confirm(
              attempt_id: attempt_id,
              method: method,
              amount: amount,
              currency_code: currency_code,
              idempotency_key: idempotency_key,
              actor_id: actor_id,
              now: decision_time
            )
            if outcome.replayed
              deferred_error = amount_mismatch_error(payment) if outcome.amount_mismatch
              result = replay_result(order, payment, outcome.attempt)
              next
            end

            payment_repository.save(
              payment,
              transaction: transaction,
              transition_context_id: transition.id
            )
            if outcome.amount_mismatch
              audit_event = audit_log.amount_mismatch(
                transaction: transaction,
                order: order,
                payment: payment,
                attempt: outcome.attempt,
                authorization: authorization,
                settlement_reference: settlement_reference,
                now: decision_time
              )
              deferred_error = amount_mismatch_error(payment)
              result = Result.new(
                order: order,
                payment: payment,
                payment_attempt: outcome.attempt,
                preparation_dispatch: nil,
                review_case: nil,
                replayed: false
              )
              settlement_transition_boundary.complete(
                transaction: transaction,
                context_id: transition.id,
                brand_audit_event_id: audit_event&.brand_event_id
              )
              next
            end


            if method == "cash"
              cash_ledger.record_receipt(
                transaction: transaction,
                authorization: authorization,
                payment: payment,
                attempt: outcome.attempt,
                occurred_at: decision_time
              )
            end

            loyalty_gateway.record_earning(
              transaction: transaction,
              order: order,
              payment: payment,
              actor_id: actor_id,
              occurred_at: decision_time
            )

            dispatch, review_case = route_success(order, payment, outcome.attempt, actor_id, decision_time)
            audit_event = audit_log.payment_confirmed(
              transaction: transaction,
              order: order,
              payment: payment,
              attempt: outcome.attempt,
              dispatch: dispatch,
              review_case: review_case,
              authorization: authorization,
              settlement_reference: settlement_reference,
              now: decision_time
            )
            result = Result.new(
              order: order,
              payment: payment,
              payment_attempt: outcome.attempt,
              preparation_dispatch: dispatch,
              review_case: review_case,
              replayed: false
            )
            settlement_transition_boundary.complete(
              transaction: transaction,
              context_id: transition.id,
              brand_audit_event_id: audit_event&.brand_event_id
            )
          end
          raise deferred_error if deferred_error
          notify_dispatch_intake(result)

          result
        rescue Application::Ports::PaymentRepository::NotFound
          raise DomainError.new("resource_not_found", "Payment was not found")
        rescue Domain::Errors::RuleViolation => error
          raise DomainError.new(error.code, error.message, details: error.details)
        rescue Application::Ports::SettlementTransitionBoundary::BusinessConflict => error
          raise DomainError.new(error.code, error.message)
        end

        private

        attr_reader :order_gateway, :payment_repository, :preparation_gateway,
          :review_case_gateway, :audit_log, :unit_of_work, :settlement_transition_boundary,
          :id_generator, :clock, :cash_ledger, :loyalty_gateway, :dispatch_intake_notifier

        def notify_dispatch_intake(result)
          return unless dispatch_intake_notifier && result&.preparation_dispatch && !result.replayed

          dispatch_intake_notifier.call
        end

        def validate_authorization_scope!(authorization, method, order, actor_id)
          trusted = Application::Contracts::SettlementAuthorization.trusted?(authorization)
          return if trusted && authorization.payment_method == method &&
            authorization.actor_id == actor_id.to_s.downcase &&
            authorization.branch_id == order.branch_id

          raise Domain::Errors::RuleViolation.new(
            "resource_not_found", "Payment is outside the authorized Branch"
          )
        end

        def settlement_values(payment, method, amount, currency_code)
          return [ payment.target_amount, payment.currency_code ] if
            method == "cash" && amount.nil? && currency_code.nil?
          return [ amount, currency_code ] unless amount.nil? || currency_code.nil?

          raise Domain::Errors::RuleViolation.new(
            "payment_amount_invalid",
            "Confirmed payment amount does not match the exact Order balance",
            details: { expected_amount: payment.target_amount, currency_code: payment.currency_code }
          )
        end

        def route_success(order, payment, attempt, actor_id, decision_time)
          if order.preparation_dispatch_eligible?(at: decision_time)
            dispatch = preparation_gateway.request_for_settlement(
              order_id: order.id.to_s,
              payment_id: payment.id.to_s,
              branch_id: order.branch_id,
              now: decision_time
            )
            [ dispatch, nil ]
          else
            if order.expire(now: decision_time, payment_unpaid: true) == :applied
              order_gateway.record_late_settlement_expiration(order:, now: decision_time)
            end
            review_case = review_case_gateway.open_late_success(
              order_id: order.id.to_s,
              payment_id: payment.id.to_s,
              payment_attempt_id: attempt.id.to_s,
              actor_id: actor_id,
              now: decision_time
            )
            [ nil, review_case ]
          end
        end

        def replay_result(order, payment, attempt)
          Result.new(
            order: order,
            payment: payment,
            payment_attempt: attempt,
            preparation_dispatch: preparation_gateway.find_by_order_id(order.id.to_s),
            review_case: review_case_gateway.find_by_attempt_id(attempt.id.to_s),
            replayed: true
          )
        end

        def amount_mismatch_error(payment)
          DomainError.new(
            "payment_amount_invalid",
            "Confirmed payment amount does not match the exact Order balance",
            details: { expected_amount: payment.target_amount, currency_code: payment.currency_code }
          )
        end
      end
    end
  end
end
