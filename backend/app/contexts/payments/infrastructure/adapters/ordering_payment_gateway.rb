module Payments
  module Infrastructure
    module Adapters
      class OrderingPaymentGateway
        include Orders::Application::Ports::PaymentGateway

        Snapshot = Orders::Application::Ports::PaymentGateway::Snapshot

        def create_or_lock_target(order_id:, amount:, currency_code:, now:)
          payment = Persistence::PaymentRecord.lock.find_by(order_id: order_id)
          if payment
            unless payment.target_amount == amount && payment.currency_code == currency_code &&
                payment.funding_status == "unpaid" && payment.attempt_activity == "idle" &&
                payment.successful_amount.zero? && payment.refunded_amount.zero? &&
                !payment.payment_attempt_records.exists?
              raise Orders::Application::Ports::PaymentGateway::TargetConflict,
                "Existing Payment is not an exact unused Order target"
            end
            return payment.id
          end

          Persistence::PaymentRecord.create!(
            order_id: order_id,
            target_amount: amount,
            currency_code: currency_code,
            created_at: now,
            updated_at: now
          ).id
        end

        alias_method :create_target, :create_or_lock_target

        def reference_for_order(order_id:)
          Persistence::PaymentRecord.find_by!(order_id: order_id).id
        end

        def lock_snapshot(order_id:)
          payment = Persistence::PaymentRecord.lock.find_by!(order_id: order_id)
          Snapshot.new(reference_id: payment.id, funding_status: payment.funding_status)
        end
      end
    end
  end
end
