module Payments
  module Application
    module Queries
      class ListPaymentActivity
        def initialize(reader:)
          @reader = reader
        end

        def call(order_id:, page_request:, authorization:, session_secret:)
          validate!(order_id, page_request, authorization, session_secret)
          facts = reader.list(
            order_id: order_id,
            cursor: page_request.cursor,
            limit: page_request.limit + 1,
            authorization: authorization,
            session_secret: session_secret
          )
          validate_facts!(facts, page_request)
          visible = facts.first(page_request.limit)
          activities = visible.map do |fact|
            Contracts::PaymentActivity.new(**fact.to_h)
          end.freeze
          next_cursor = if facts.length > page_request.limit
            last = visible.last
            Contracts::PaymentActivityCursor.new(
              occurred_at: last.occurred_at,
              activity_type: last.activity_type,
              id: last.id
            )
          end
          Contracts::PaymentActivityPage.new(
            activities: activities,
            limit: page_request.limit,
            next_cursor: next_cursor
          )
        end

        private

        attr_reader :reader

        def validate!(order_id, request, authorization, session_secret)
          valid = order_id.is_a?(String) && Domain::Aggregates::Payment::UUID_FORMAT.match?(order_id) &&
            request.instance_of?(Contracts::PaymentActivityPageRequest) &&
            Contracts::FinancialOperationAuthorization.trusted?(authorization) &&
            authorization.capability == "pos.payments.review.read" &&
            session_secret.is_a?(String) && !session_secret.empty?
          return if valid

          raise Domain::Errors::RuleViolation.new(
            "forbidden", "Payment activity review is not authorized"
          )
        end

        def validate_facts!(facts, request)
          unless facts.is_a?(Array) && facts.length <= request.limit + 1 &&
              facts.all? { |fact| valid_fact?(fact, request.cursor) } &&
              facts.each_cons(2).all? { |left, right| ordered?(left, right) }
            raise Domain::Errors::RuleViolation.new(
              "service_unavailable", "Payment activity evidence is inconsistent"
            )
          end
        end

        def valid_fact?(fact, cursor)
          fact.is_a?(Ports::PaymentActivityReadModel::Fact) &&
            Domain::Aggregates::Payment::UUID_FORMAT.match?(fact.id.to_s) &&
            Contracts::PaymentActivityCursor::ACTIVITY_TYPES.include?(fact.activity_type) &&
            fact.occurred_at.respond_to?(:to_time) &&
            fact.status.is_a?(String) && !fact.status.empty? &&
            (fact.amount.nil? || fact.amount.is_a?(Integer) && fact.amount.positive?) &&
            (fact.currency_code.nil? || fact.currency_code.match?(/\A[A-Z]{3}\z/)) &&
            after_cursor?(fact, cursor)
        end

        def after_cursor?(fact, cursor)
          return true unless cursor

          occurred_at = fact.occurred_at.to_time.utc
          occurred_at < cursor.occurred_at ||
            (occurred_at == cursor.occurred_at && fact.activity_type > cursor.activity_type) ||
            (occurred_at == cursor.occurred_at && fact.activity_type == cursor.activity_type &&
              fact.id > cursor.id)
        end

        def ordered?(left, right)
          left_time = left.occurred_at.to_time.utc
          right_time = right.occurred_at.to_time.utc
          left_time > right_time ||
            (left_time == right_time && left.activity_type < right.activity_type) ||
            (left_time == right_time && left.activity_type == right.activity_type &&
              left.id < right.id)
        end
      end
    end
  end
end
