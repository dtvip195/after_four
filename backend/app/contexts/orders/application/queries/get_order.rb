module Orders
  module Application
    module Queries
      class GetOrder
        Contracts = Application::Contracts
        Port = Application::Ports::OrderReadModel
        Result = Contracts::GetOrderResult

        def initialize(reader:)
          @reader = reader
        end

        def call(branch_reference:, order_reference:, read_scope:)
          return Result.invalid unless branch_reference.instance_of?(Contracts::BranchReference)
          return Result.invalid unless order_reference.instance_of?(Contracts::OrderReference)
          return Result.invalid unless valid_read_scope?(read_scope, branch_reference)

          map_result(
            reader.find(
              branch_reference: branch_reference,
              order_reference: order_reference,
              read_scope:
            ),
            branch_reference,
            order_reference
          )
        rescue StandardError, NotImplementedError
          raise Errors::UnexpectedFailure, Errors::UnexpectedFailure::MESSAGE, [], cause: nil
        end

        private

        attr_reader :reader

        def valid_read_scope?(scope, branch_reference)
          Contracts::OrderReadScope.trusted?(scope) &&
            scope.branch_id == branch_reference.value
        end

        def map_result(read_result, branch_reference, order_reference)
          return Result.inconsistent unless read_result.is_a?(Port::FindResult)
          return Result.not_found if read_result.not_found?
          return Result.inconsistent if read_result.inconsistent?
          return unavailable(read_result.failure_reference) if read_result.unavailable?
          return Result.inconsistent unless read_result.found?
          return Result.inconsistent unless valid_fact?(read_result.fact, branch_reference, order_reference)

          Result.found(detail_view(read_result.fact))
        end

        def unavailable(reference)
          return Result.inconsistent unless reference.instance_of?(Contracts::SafeFailureReference)

          Result.unavailable(reference)
        end

        def valid_fact?(fact, branch_reference, order_reference)
          fact.is_a?(Port::DetailFact) && fact.id == order_reference.value &&
            fact.branch_id == branch_reference.value &&
            Domain::Aggregates::Order::STATUSES.include?(fact.status) &&
            Domain::ValueObjects::ServiceChannel::VALUES.include?(fact.channel) &&
            valid_table_reference?(fact) &&
            fact.order_number.is_a?(String) && !fact.order_number.strip.empty? &&
            valid_total?(fact) &&
            (fact.customer_profile_id.nil? || uuid?(fact.customer_profile_id)) &&
            fact.currency_code.is_a?(String) && fact.currency_code.match?(/\A[A-Z]{3}\z/) &&
            fact.lock_version.is_a?(Integer) && fact.lock_version >= 0 &&
            valid_optional_time?(fact.confirmed_at) && valid_optional_time?(fact.payment_expires_at) &&
            fact.items.is_a?(Array) && fact.items.all? { |item| valid_item?(item, fact.currency_code) } &&
            fact.created_at.respond_to?(:iso8601) && fact.updated_at.respond_to?(:iso8601)
        end

        def valid_total?(fact)
          fact.total_amount.is_a?(Integer) &&
            (fact.status == "draft" ? fact.total_amount >= 0 : fact.total_amount.positive?) &&
            fact.gross_total_amount.is_a?(Integer) && fact.gross_total_amount >= fact.total_amount &&
            fact.loyalty_redemption_amount.is_a?(Integer) &&
            fact.loyalty_redemption_amount >= 0 &&
            fact.total_amount == fact.gross_total_amount - fact.loyalty_redemption_amount
        end

        def uuid?(value)
          value.is_a?(String) && Contracts::BranchReference::UUID_PATTERN.match?(value)
        end

        def valid_item?(item, order_currency)
          item.is_a?(Port::ItemFact) &&
            item.id.is_a?(String) && !item.id.empty? &&
            [ item.category_id, item.product_id, item.variant_id, item.price_version_id ]
              .all? { |value| value.is_a?(String) && !value.empty? } &&
            [ item.category_name, item.product_name, item.variant_name,
              item.publication_decision_reference ].all? { |value| value.is_a?(String) && !value.empty? } &&
            item.quantity.is_a?(Integer) && item.quantity.between?(1, 99) &&
            item.unit_price_amount.is_a?(Integer) && item.unit_price_amount.positive? &&
            item.line_total_amount == item.unit_price_amount * item.quantity &&
            item.currency_code == order_currency && item.menu_revision.is_a?(Integer) &&
            item.menu_revision >= 0 && item.quote_evidence_fingerprint.is_a?(String) &&
            item.quote_evidence_fingerprint.match?(/\A[0-9a-f]{64}\z/) &&
            item.quote_evaluated_at.respond_to?(:iso8601) &&
            item.quote_accepted_at.respond_to?(:iso8601) && valid_optional_time?(item.confirmed_at)
        end

        def valid_optional_time?(value)
          value.nil? || value.respond_to?(:iso8601)
        end

        def valid_table_reference?(fact)
          return fact.table_reference.nil? unless fact.channel == "dine_in"
          return true if fact.table_reference.nil?

          Domain::ValueObjects::TableReference.new(fact.table_reference)
          true
        rescue ArgumentError
          false
        end

        def detail_view(fact)
          Contracts::OrderDetailView.new(
            **fact.to_h.merge(
              items: fact.items.map { |item| Contracts::OrderItemView.new(**item.to_h) }.freeze
            )
          )
        end
      end
    end
  end
end
