module Orders
  module Domain
    module Aggregates
      class Order
        STATUSES = %w[draft confirmed held expired cancelled closed].freeze
        UUID_FORMAT = /\A[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}\z/i
        FINGERPRINT_FORMAT = /\A[0-9a-f]{64}\z/

        attr_reader :id, :branch_id, :created_by_actor_id, :order_number, :channel, :table_reference, :status,
          :total, :creation_idempotency_key, :creation_request_fingerprint,
          :confirmation_idempotency_key, :confirmation_request_fingerprint, :confirmed_at,
          :payment_expires_at, :expired_at,
          :held_at, :hold_reason, :hold_idempotency_key, :commercial_schema_version,
          :customer_profile_id, :gross_total_amount, :loyalty_redemption_amount,
          :lock_version, :created_at, :updated_at
        attr_reader :items

        def self.draft(
          id:,
          branch_id:,
          created_by_actor_id:,
          order_number:,
          channel:,
          table_reference: nil,
          total:,
          creation_idempotency_key:,
          creation_request_fingerprint:,
          created_at:
        )
          new(
            id: id,
            branch_id: branch_id,
            created_by_actor_id: created_by_actor_id,
            order_number: order_number,
            channel: channel,
            table_reference: table_reference,
            status: "draft",
            total: total,
            creation_idempotency_key: creation_idempotency_key,
            creation_request_fingerprint: creation_request_fingerprint,
            commercial_schema_version: 2,
            customer_profile_id: nil,
            gross_total_amount: 0,
            loyalty_redemption_amount: 0,
            lock_version: 0,
            created_at: created_at,
            updated_at: created_at
          )
        end

        def initialize(
          id:,
          branch_id:,
          created_by_actor_id:,
          order_number:,
          channel:,
          table_reference: nil,
          status:,
          total:,
          creation_idempotency_key:,
          creation_request_fingerprint:,
          lock_version:,
          created_at:,
          updated_at:,
          items: [],
          commercial_schema_version: 1,
          confirmation_idempotency_key: nil,
          confirmation_request_fingerprint: nil,
          confirmed_at: nil,
          payment_expires_at: nil,
          expired_at: nil,
          held_at: nil,
          hold_reason: nil,
          hold_idempotency_key: nil,
          customer_profile_id: nil,
          gross_total_amount: nil,
          loyalty_redemption_amount: 0
        )
          @id = id.is_a?(ValueObjects::OrderId) ? id : ValueObjects::OrderId.new(id)
          @branch_id = canonical_uuid(branch_id, "Branch identity")
          @created_by_actor_id = canonical_uuid(created_by_actor_id, "Actor identity")
          @order_number = ValueObjects::OrderNumber.new(order_number).to_s
          @channel = channel.is_a?(ValueObjects::ServiceChannel) ? channel : ValueObjects::ServiceChannel.new(channel)
          @table_reference = ValueObjects::TableReference.optional(table_reference)&.to_s
          if @channel.to_s != "dine_in" && @table_reference
            raise ArgumentError, "Only a dine-in Order may have a table reference"
          end
          raise ArgumentError, "Order status is invalid" unless STATUSES.include?(status)
          raise ArgumentError, "Order total must be OrderTotal" unless total.is_a?(ValueObjects::OrderTotal)

          @status = status
          @total = total
          @creation_idempotency_key = required_text(creation_idempotency_key, "Creation idempotency key")
          unless creation_request_fingerprint.to_s.match?(FINGERPRINT_FORMAT)
            raise ArgumentError, "Creation request fingerprint must be a lowercase SHA-256 digest"
          end
          @creation_request_fingerprint = creation_request_fingerprint.to_s
          @confirmation_idempotency_key = confirmation_idempotency_key
          if confirmation_request_fingerprint && !confirmation_request_fingerprint.to_s.match?(FINGERPRINT_FORMAT)
            raise ArgumentError, "Confirmation request fingerprint must be a lowercase SHA-256 digest"
          end
          @confirmation_request_fingerprint = confirmation_request_fingerprint
          @commercial_schema_version = Integer(commercial_schema_version)
          unless [ 1, 2 ].include?(@commercial_schema_version)
            raise ArgumentError, "Commercial schema version is invalid"
          end
          @confirmed_at = confirmed_at
          @payment_expires_at = payment_expires_at
          @expired_at = expired_at
          @held_at = held_at
          @hold_reason = hold_reason
          @hold_idempotency_key = hold_idempotency_key
          @customer_profile_id = customer_profile_id && canonical_uuid(customer_profile_id, "Customer identity")
          @gross_total_amount = Integer(gross_total_amount || total.amount)
          @loyalty_redemption_amount = Integer(loyalty_redemption_amount)
          if @gross_total_amount.negative? || @loyalty_redemption_amount.negative?
            raise ArgumentError, "Order commercial totals must be nonnegative"
          end
          @lock_version = Integer(lock_version)
          raise ArgumentError, "Order lock version must be nonnegative" if @lock_version.negative?

          @created_at = required_value(created_at, "Order creation timestamp")
          @updated_at = required_value(updated_at, "Order update timestamp")
          unless items.is_a?(Array) && items.all? { |item| item.is_a?(Entities::OrderItem) }
            raise ArgumentError, "Order items must be OrderItem entities"
          end
          @items = items.dup.freeze

          validate_lifecycle_evidence!
          validate_total!
        end

        def add_item(id:, terms:, quantity:, note:, expected_version:, now:)
          matching = items.find { |candidate| candidate.same_commercial_line?(terms:, note:) }
          # Adding the same commercial line is a commutative operation. The
          # repository locks this Order row, so a request that arrived with a
          # slightly older version can safely merge into the line that won the
          # lock. Non-mergeable stale requests still fail closed below.
          allow_stale_merge = matching && expected_version.to_i <= lock_version
          ensure_editable!(expected_version, allow_stale_version: allow_stale_merge)
          if matching
            matching.change_quantity(quantity: matching.quantity + quantity, now: now)
            record_draft_mutation!(now)
            return matching
          end

          item = Entities::OrderItem.new(
            id: id,
            terms: terms,
            quantity: quantity,
            note: note,
            created_at: now,
            updated_at: now
          )
          @items = (items + [ item ]).freeze
          record_draft_mutation!(now)
          item
        end

        def change_item_quantity(item_id:, quantity:, expected_version:, now:)
          ensure_editable!(expected_version)
          item = find_item(item_id)
          item.change_quantity(quantity: quantity, now: now)
          record_draft_mutation!(now)
          item
        end

        def reprice_item(item_id:, terms:, expected_version:, now:)
          ensure_editable!(expected_version)
          item = find_item(item_id)
          item.reprice(terms: terms, now: now)
          record_draft_mutation!(now)
          item
        end

        def remove_item(item_id:, expected_version:, now:)
          ensure_editable!(expected_version)
          item = find_item(item_id)
          @items = items.reject { |candidate| candidate.equal?(item) }.freeze
          record_draft_mutation!(now)
          item
        end

        def reprice_items(replacements:, expected_version:, now:)
          ensure_editable!(expected_version)
          unless replacements.is_a?(Hash) && replacements.keys.sort == items.map(&:id).sort
            raise Errors::RuleViolation.new("invalid_request", "Reprice must cover every Order Item")
          end

          items.each { |item| item.reprice(terms: replacements.fetch(item.id), now: now) }
          record_draft_mutation!(now)
          items
        end

        def change_table_reference(reference:, expected_version:, now:)
          ensure_editable!(expected_version)
          unless channel.to_s == "dine_in"
            raise Errors::RuleViolation.new(
              "invalid_table_reference",
              "Only a dine-in Order may have a table reference"
            )
          end
          normalized = ValueObjects::TableReference.optional(reference)&.to_s
          if normalized == table_reference
            raise Errors::RuleViolation.new(
              "invalid_state_transition",
              "Table reference is already in the requested state"
            )
          end
          previous = table_reference
          @table_reference = normalized
          @lock_version += 1
          @updated_at = now
          previous
        rescue ArgumentError
          raise Errors::RuleViolation.new(
            "invalid_table_reference",
            "Table reference must contain at most 32 printable characters"
          )
        end

        def associate_customer(customer_id:, expected_version:, now:)
          unless status == "draft"
            raise Errors::RuleViolation.new(
              "order_not_editable", "Only a Draft Order can identify a Customer"
            )
          end
          ensure_version!(expected_version, include_current_version: true)
          normalized = canonical_uuid(customer_id, "Customer identity")
          return :replayed if customer_profile_id == normalized
          if customer_profile_id
            raise Errors::RuleViolation.new(
              "customer_already_associated", "The Order already identifies a different Customer"
            )
          end
          @customer_profile_id = normalized
          @lock_version += 1
          @updated_at = now
          :applied
        rescue ArgumentError
          raise Errors::RuleViolation.new("invalid_request", "Customer identity is invalid")
        end

        def apply_loyalty_redemption(amount:, expected_version:, now:)
          unless status == "draft" && customer_profile_id && loyalty_redemption_amount.zero?
            raise Errors::RuleViolation.new(
              "loyalty_redemption_invalid",
              "Loyalty redemption requires an identified Draft Order without a prior redemption"
            )
          end
          ensure_version!(expected_version, include_current_version: true)
          value = Integer(amount)
          unless value.positive? && value < gross_total_amount
            raise Errors::RuleViolation.new(
              "loyalty_redemption_invalid", "Loyalty redemption must leave a payable Order balance"
            )
          end
          @loyalty_redemption_amount = value
          @total = ValueObjects::OrderTotal.new(
            amount: gross_total_amount - value,
            currency_code: total.currency_code
          )
          @lock_version += 1
          @updated_at = now
          :applied
        rescue ArgumentError, TypeError
          raise Errors::RuleViolation.new("loyalty_redemption_invalid", "Loyalty redemption is invalid")
        end

        def confirm(idempotency_key:, expected_version:, now:, payment_window:, request_fingerprint: nil)
          if confirmation_idempotency_key == idempotency_key
            if confirmation_request_fingerprint && confirmation_request_fingerprint != request_fingerprint
              raise Errors::RuleViolation.new(
                "idempotency_conflict",
                "Confirmation key was already used with different input"
              )
            end
            return :replayed
          end

          unless status == "draft"
            raise Errors::RuleViolation.new(
              "invalid_state_transition",
              "Only a draft Order can be confirmed"
            )
          end
          ensure_version!(expected_version, include_current_version: true)
          if items.empty?
            raise Errors::RuleViolation.new("empty_order", "An Order must contain an item before confirmation")
          end
          if request_fingerprint && !request_fingerprint.to_s.match?(FINGERPRINT_FORMAT)
            raise Errors::RuleViolation.new("invalid_request", "Confirmation fingerprint is invalid")
          end

          @status = "confirmed"
          @confirmation_idempotency_key = idempotency_key
          @confirmation_request_fingerprint = request_fingerprint
          @confirmed_at = now
          @payment_expires_at = payment_window.deadline_from(now)
          items.each { |item| item.confirm!(now: now) }
          @lock_version += 1
          @updated_at = now
          :applied
        end

        def hold(reason:, idempotency_key:, expected_version:, now:, payment_unpaid:)
          if reason.to_s.strip.empty?
            raise Errors::RuleViolation.new("reason_required", "A hold reason is required")
          end
          return :replayed if hold_idempotency_key == idempotency_key

          ensure_version!(expected_version, include_current_version: false)
          unless status == "confirmed" && payment_unpaid
            raise Errors::RuleViolation.new(
              "invalid_state_transition",
              "Only a confirmed unpaid Order can be held"
            )
          end

          @status = "held"
          @held_at = now
          @hold_reason = reason
          @hold_idempotency_key = idempotency_key
          @lock_version += 1
          @updated_at = now
          :applied
        end

        def hold_payment_check_required?(idempotency_key:)
          status == "confirmed" && hold_idempotency_key != idempotency_key
        end

        def expire(now:, payment_unpaid:)
          return :ineligible unless status == "confirmed"
          return :ineligible unless payment_expires_at && payment_expires_at <= now
          return :ineligible unless payment_unpaid

          @status = "expired"
          @expired_at = now
          @lock_version += 1
          @updated_at = now
          :applied
        end

        def payment_settlement_eligible?
          %w[confirmed held expired].include?(status)
        end

        def preparation_dispatch_eligible?(at:)
          status == "confirmed" && payment_expires_at && at < payment_expires_at
        end

        private

        def ensure_editable!(expected_version, allow_stale_version: false)
          unless status == "draft"
            raise Errors::RuleViolation.new("order_not_editable", "Only a Draft Order can be edited")
          end
          if loyalty_redemption_amount.positive?
            raise Errors::RuleViolation.new(
              "order_not_editable", "Reverse the Loyalty redemption before editing Order Items"
            )
          end
          ensure_version!(expected_version, include_current_version: true) unless allow_stale_version
        end

        def find_item(item_id)
          canonical = item_id.to_s.downcase
          items.find { |item| item.id == canonical } ||
            raise(Errors::RuleViolation.new("order_item_not_found", "Order Item was not found"))
        end

        def record_draft_mutation!(now)
          total_amount = items.sum(&:line_total_amount)
          if total_amount > Entities::OrderItem::MAX_AMOUNT
            raise Errors::RuleViolation.new("amount_out_of_range", "Order total exceeds bigint")
          end
          currencies = items.map { |item| item.terms.currency_code }.uniq
          if currencies.length > 1 || (currencies.one? && currencies.first != total.currency_code)
            raise Errors::RuleViolation.new("currency_mismatch", "Order Item currency does not match Order")
          end

          @gross_total_amount = total_amount
          @total = ValueObjects::OrderTotal.new(
            amount: total_amount - loyalty_redemption_amount,
            currency_code: total.currency_code
          )
          @lock_version += 1
          @updated_at = now
        end

        def validate_total!
          if items.empty?
            if commercial_schema_version == 2 && total.positive?
              raise ArgumentError, "empty POS 2D Draft must have a zero total"
            end
            return
          end

          expected = items.sum(&:line_total_amount)
          raise ArgumentError, "Order gross total does not equal its items" unless expected == gross_total_amount
          unless total.amount == gross_total_amount - loyalty_redemption_amount &&
              (loyalty_redemption_amount.zero? || loyalty_redemption_amount < gross_total_amount)
            raise ArgumentError, "Order net total does not reflect its Loyalty redemption"
          end
        end

        def canonical_uuid(value, label)
          canonical = value.to_s.downcase
          raise ArgumentError, "#{label} must be a UUID" unless canonical.match?(UUID_FORMAT)

          canonical
        end

        def required_text(value, label)
          text = value.to_s
          raise ArgumentError, "#{label} is required" if text.strip.empty?

          text
        end

        def required_value(value, label)
          raise ArgumentError, "#{label} is required" if value.nil?

          value
        end

        def validate_lifecycle_evidence!
          case status
          when "draft"
            reject_evidence!(:confirmation, confirmation_evidence)
            reject_evidence!(:hold, hold_evidence)
            reject_evidence!(:expiration, expiration_evidence)
          when "confirmed"
            require_evidence!(:confirmation, confirmation_evidence)
            reject_evidence!(:hold, hold_evidence)
            reject_evidence!(:expiration, expiration_evidence)
          when "held"
            require_evidence!(:confirmation, confirmation_evidence)
            require_evidence!(:hold, hold_evidence)
            require_nonblank_hold_reason!
            reject_evidence!(:expiration, expiration_evidence)
          when "expired"
            require_evidence!(:confirmation, confirmation_evidence)
            require_evidence!(:expiration, expiration_evidence)
            reject_evidence!(:hold, hold_evidence)
          end
        end

        def confirmation_evidence
          {
            confirmation_idempotency_key: confirmation_idempotency_key,
            confirmed_at: confirmed_at,
            payment_expires_at: payment_expires_at
          }
        end

        def hold_evidence
          {
            hold_idempotency_key: hold_idempotency_key,
            hold_reason: hold_reason,
            held_at: held_at
          }
        end

        def expiration_evidence
          { expired_at: expired_at }
        end

        def require_nonblank_hold_reason!
          return unless hold_reason.respond_to?(:strip) && hold_reason.strip.empty?

          raise ArgumentError, "Hold evidence is incomplete: hold_reason"
        end

        def require_evidence!(kind, evidence)
          missing = evidence.select do |_field, value|
            value.nil? || value == ""
          end.keys
          return if missing.empty?

          raise ArgumentError, "#{kind.to_s.capitalize} evidence is incomplete: #{missing.join(', ')}"
        end

        def reject_evidence!(kind, evidence)
          contradictory = evidence.reject { |_field, value| value.nil? }.keys
          return if contradictory.empty?

          raise ArgumentError, "#{kind.to_s.capitalize} evidence contradicts #{status} status: #{contradictory.join(', ')}"
        end

        def ensure_version!(expected_version, include_current_version:)
          return if lock_version == expected_version

          details = include_current_version ? { current_version: lock_version } : {}
          raise Errors::RuleViolation.new(
            "concurrent_modification",
            "Order version does not match",
            details: details
          )
        end
      end
    end
  end
end
