require "securerandom"

module Loyalty
  module Infrastructure
    module Persistence
      class ActiveRecordRepository
        def ensure_account(customer:, now:, id: SecureRandom.uuid)
          account = LoyaltyAccountRecord.find_or_create_by!(customer_profile_id: customer.fetch(:id)) do |row|
            row.id = id
            row.organization_id = customer.fetch(:organization_id)
            row.brand_id = customer.fetch(:brand_id)
            row.status = customer.fetch(:lifecycle_status) == "anonymized" ? "frozen" : "active"
            row.points_balance = 0
            row.movement_sequence = 0
            row.created_at = now
            row.updated_at = now
          end
          account_view(account)
        end

        def snapshot(organization_id:, customer_id:)
          account = LoyaltyAccountRecord.find_by!(
            organization_id: organization_id, customer_profile_id: customer_id
          )
          entries = LoyaltyLedgerEntryRecord.where(loyalty_account_id: account.id)
            .order(sequence_number: :desc).limit(100)
          account_view(account).merge(entries: entries.map { |entry| entry_view(entry) })
        rescue ActiveRecord::RecordNotFound
          raise_not_found!
        end

        def redeem(organization_id:, branch_id:, actor_id:, customer_id:, order_id:, points:,
          order_total:, idempotency_key:, now:, redemption_id: SecureRandom.uuid,
          entry_id: SecureRandom.uuid)
          requested = Integer(points)
          key = command_key(idempotency_key)
          result = LoyaltyAccountRecord.transaction do
            account = LoyaltyAccountRecord.lock.find_by!(
              organization_id: organization_id, customer_profile_id: customer_id
            )
            ensure_active!(account)
            replay = LoyaltyLedgerEntryRecord.find_by(
              loyalty_account_id: account.id, idempotency_key: key
            )
            if replay
              redemption = OrderLoyaltyRedemptionRecord.find_by!(ledger_entry_id: replay.id)
              expected_amount = Domain::Policies::PointsPolicy.redemption_value(
                points: requested, order_total: order_total
              )
              unless redemption.organization_id == organization_id &&
                  redemption.branch_id == branch_id && redemption.order_id == order_id &&
                  redemption.actor_id == actor_id && redemption.requested_points == requested &&
                  redemption.amount_vnd == expected_amount
                raise Domain::Errors::RuleViolation.new(
                  "idempotency_conflict", "Redemption request was already used with different input"
                )
              end
              next [ redemption_view(redemption, replay, account), true ]
            end

            if requested > account.points_balance
              raise Domain::Errors::RuleViolation.new(
                "insufficient_points", "The Loyalty Account does not have enough available points"
              )
            end
            amount = Domain::Policies::PointsPolicy.redemption_value(
              points: requested, order_total: order_total
            )
            applied_points = amount / Domain::Policies::PointsPolicy::REDEMPTION_VALUE_VND
            entry = append!(
              account: account,
              id: entry_id,
              branch_id: branch_id,
              actor_id: actor_id,
              movement_type: "redeem",
              points_delta: -applied_points,
              source_type: "order",
              source_id: order_id,
              idempotency_key: key,
              reason: "Applied to authoritative Order total",
              now: now
            )
            redemption = OrderLoyaltyRedemptionRecord.create!(
              id: redemption_id,
              order_id: order_id,
              loyalty_account_id: account.id,
              ledger_entry_id: entry.id,
              organization_id: organization_id,
              branch_id: branch_id,
              requested_points: requested,
              points: applied_points,
              amount_vnd: amount,
              status: "applied",
              actor_id: actor_id,
              idempotency_key: key,
              applied_at: now
            )
            [ redemption_view(redemption, entry, account), false ]
          end
          result
        rescue ActiveRecord::RecordNotFound
          raise_not_found!
        rescue ArgumentError, TypeError
          raise_invalid!
        end

        def earn_for_payment(customer:, branch_id:, actor_id:, payment_id:, paid_amount:, now:)
          points = Domain::Policies::PointsPolicy.earned_points(paid_amount)
          return nil if points.zero?
          entry = LoyaltyAccountRecord.transaction do
            account = LoyaltyAccountRecord.lock.find_by!(customer_profile_id: customer.fetch(:id))
            ensure_active!(account)
            existing = LoyaltyLedgerEntryRecord.find_by(
              loyalty_account_id: account.id,
              source_type: "payment",
              source_id: payment_id,
              movement_type: "earn"
            )
            next existing if existing

            append!(
              account: account,
              id: SecureRandom.uuid,
              branch_id: branch_id,
              actor_id: actor_id,
              movement_type: "earn",
              points_delta: points,
              source_type: "payment",
              source_id: payment_id,
              idempotency_key: "loyalty-earn-payment-#{payment_id}",
              reason: "Eligible completed Payment",
              now: now
            )
          end
          entry_view(entry)
        rescue ActiveRecord::RecordNotFound
          nil
        end

        def reverse_for_refund(customer_id:, branch_id:, actor_id:, payment_id:, refund_id:,
          paid_amount:, cumulative_refunded_amount:, now:)
          account = LoyaltyAccountRecord.lock.find_by!(customer_profile_id: customer_id)
          earning = LoyaltyLedgerEntryRecord.find_by(
            loyalty_account_id: account.id,
            source_type: "payment",
            source_id: payment_id,
            movement_type: "earn"
          )
          return nil unless earning
          existing = LoyaltyLedgerEntryRecord.find_by(
            loyalty_account_id: account.id,
            source_type: "refund",
            source_id: refund_id,
            movement_type: "refund_reversal"
          )
          return entry_view(existing) if existing

          target = Domain::Policies::PointsPolicy.refunded_earned_points(
            earned_points: earning.points_delta,
            paid_amount: paid_amount,
            cumulative_refunded_amount: cumulative_refunded_amount
          )
          already_reversed = -LoyaltyLedgerEntryRecord.where(
            loyalty_account_id: account.id,
            reversal_of_entry_id: earning.id,
            movement_type: "refund_reversal"
          ).sum(:points_delta)
          delta = target - already_reversed
          return nil unless delta.positive?

          entry_view(append!(
            account: account,
            id: SecureRandom.uuid,
            branch_id: branch_id,
            actor_id: actor_id,
            movement_type: "refund_reversal",
            points_delta: -delta,
            source_type: "refund",
            source_id: refund_id,
            idempotency_key: "loyalty-refund-reversal-#{refund_id}",
            reversal_of_entry_id: earning.id,
            reason: "Proportional reversal after successful Refund",
            now: now
          ))
        rescue ActiveRecord::RecordNotFound
          nil
        end

        def request_adjustment(organization_id:, branch_id:, actor_id:, customer_id:, points_delta:,
          reason:, idempotency_key:, now:, id: SecureRandom.uuid)
          account = LoyaltyAccountRecord.find_by!(
            organization_id: organization_id, customer_profile_id: customer_id
          )
          delta = Integer(points_delta)
          raise_invalid! if delta.zero?
          text = required_text(reason, 500)
          key = command_key(idempotency_key)
          replay = LoyaltyAdjustmentRequestRecord.find_by(
            organization_id: organization_id, idempotency_key: key
          )
          if replay
            unless replay.loyalty_account_id == account.id && replay.branch_id == branch_id &&
                replay.points_delta == delta && replay.reason == text &&
                replay.requested_by_actor_id == actor_id
              raise Domain::Errors::RuleViolation.new(
                "idempotency_conflict", "Adjustment request was already used with different input"
              )
            end
            return [ adjustment_view(replay), true ]
          end
          record = LoyaltyAdjustmentRequestRecord.create!(
            id: id,
            loyalty_account_id: account.id,
            organization_id: organization_id,
            branch_id: branch_id,
            points_delta: delta,
            reason: text,
            status: "requested",
            requested_by_actor_id: actor_id,
            idempotency_key: key,
            created_at: now,
            updated_at: now
          )
          [ adjustment_view(record), false ]
        rescue ActiveRecord::RecordNotFound
          raise_not_found!
        rescue ActiveRecord::RecordNotUnique
          replay_adjustment!(
            organization_id:, account_id: account.id, branch_id:, points_delta: delta,
            reason: text, actor_id:, idempotency_key: key
          )
        rescue ArgumentError, TypeError
          raise_invalid!
        end

        def decide_adjustment(organization_id:, actor_id:, authority_kind:, request_id:, decision:,
          expected_version:, idempotency_key:, now:)
          decision_text = decision.to_s
          unless authority_kind == :owner && %w[approve reject].include?(decision_text)
            raise Domain::Errors::RuleViolation.new(
              "forbidden", "Only an Owner may decide a Loyalty adjustment"
            )
          end
          version = Integer(expected_version)
          key = command_key(idempotency_key)
          LoyaltyAdjustmentRequestRecord.transaction do
            request = LoyaltyAdjustmentRequestRecord.lock.find_by!(
              id: request_id, organization_id: organization_id
            )
            if request.decision_idempotency_key
              next replay_adjustment_decision!(
                request, actor_id:, decision: decision_text, expected_version: version,
                idempotency_key: key
              )
            end
            raise_invalid! unless request.status == "requested" && request.lock_version == version
            if request.requested_by_actor_id == actor_id
              raise Domain::Errors::RuleViolation.new(
                "actor_separation_required", "The requester cannot approve their own Loyalty adjustment"
              )
            end
            entry = nil
            if decision_text == "approve"
              account = LoyaltyAccountRecord.lock.find(request.loyalty_account_id)
              entry = append!(
                account: account,
                id: SecureRandom.uuid,
                branch_id: request.branch_id,
                actor_id: actor_id,
                movement_type: "manual_adjustment",
                points_delta: request.points_delta,
                source_type: "loyalty_adjustment_request",
                source_id: request.id,
                idempotency_key: key,
                reason: request.reason,
                now: now
              )
            end
            request.update!(
              status: decision_text == "approve" ? "approved" : "rejected",
              decided_by_actor_id: actor_id,
              decision_idempotency_key: key,
              ledger_entry_id: entry&.id,
              decided_at: now,
              updated_at: now
            )
            [ adjustment_view(request), false ]
          end
        rescue ActiveRecord::RecordNotFound
          raise_not_found!
        rescue ActiveRecord::RecordNotUnique
          replay_adjustment_decision_by_key!(
            organization_id:, request_id:, actor_id:, decision: decision_text,
            expected_version: version, idempotency_key: key
          )
        rescue ArgumentError, TypeError
          raise_invalid!
        end

        def freeze_for_anonymization(customer_id:, now:)
          LoyaltyAccountRecord.where(customer_profile_id: customer_id).update_all(
            status: "frozen", updated_at: now
          )
        end

        private

        def append!(account:, id:, branch_id:, actor_id:, movement_type:, points_delta:,
          source_type:, source_id:, idempotency_key:, reason:, now:, reversal_of_entry_id: nil)
          sequence = account.movement_sequence + 1
          balance = account.points_balance + points_delta
          entry = LoyaltyLedgerEntryRecord.create!(
            id: id,
            loyalty_account_id: account.id,
            organization_id: account.organization_id,
            branch_id: branch_id,
            sequence_number: sequence,
            movement_type: movement_type,
            points_delta: points_delta,
            balance_after: balance,
            source_type: source_type,
            source_id: source_id,
            reversal_of_entry_id: reversal_of_entry_id,
            actor_id: actor_id,
            reason: reason,
            idempotency_key: idempotency_key,
            effective_at: now,
            recorded_at: now
          )
          account.update!(points_balance: balance, movement_sequence: sequence, updated_at: now)
          entry
        end

        def account_view(account)
          {
            id: account.id,
            customer_id: account.customer_profile_id,
            status: account.status,
            points_balance: account.points_balance,
            movement_sequence: account.movement_sequence,
            version: account.lock_version
          }
        end

        def entry_view(entry)
          {
            id: entry.id,
            branch_id: entry.branch_id,
            sequence_number: entry.sequence_number,
            movement_type: entry.movement_type,
            points_delta: entry.points_delta,
            balance_after: entry.balance_after,
            source_type: entry.source_type,
            source_id: entry.source_id,
            reversal_of_entry_id: entry.reversal_of_entry_id,
            reason: entry.reason,
            effective_at: entry.effective_at
          }
        end

        def redemption_view(redemption, entry, account)
          {
            id: redemption.id,
            order_id: redemption.order_id,
            customer_id: account.customer_profile_id,
            points: redemption.points,
            amount_vnd: redemption.amount_vnd,
            status: redemption.status,
            ledger_entry: entry_view(entry),
            points_balance: entry.balance_after
          }
        end

        def adjustment_view(record)
          {
            id: record.id,
            loyalty_account_id: record.loyalty_account_id,
            branch_id: record.branch_id,
            points_delta: record.points_delta,
            reason: record.reason,
            status: record.status,
            requested_by_actor_id: record.requested_by_actor_id,
            decided_by_actor_id: record.decided_by_actor_id,
            ledger_entry_id: record.ledger_entry_id,
            version: record.lock_version
          }
        end

        def replay_adjustment!(organization_id:, account_id:, branch_id:, points_delta:,
          reason:, actor_id:, idempotency_key:)
          record = LoyaltyAdjustmentRequestRecord.find_by!(
            organization_id: organization_id, idempotency_key: idempotency_key
          )
          unless record.loyalty_account_id == account_id && record.branch_id == branch_id &&
              record.points_delta == points_delta && record.reason == reason &&
              record.requested_by_actor_id == actor_id
            raise Domain::Errors::RuleViolation.new(
              "idempotency_conflict", "Adjustment request was already used with different input"
            )
          end
          [ adjustment_view(record), true ]
        rescue ActiveRecord::RecordNotFound
          raise Domain::Errors::RuleViolation.new(
            "concurrent_modification", "Adjustment request could not be replayed safely"
          )
        end

        def replay_adjustment_decision_by_key!(organization_id:, request_id:, actor_id:, decision:,
          expected_version:, idempotency_key:)
          request = LoyaltyAdjustmentRequestRecord.find_by!(
            organization_id: organization_id, decision_idempotency_key: idempotency_key
          )
          unless request.id == request_id
            raise Domain::Errors::RuleViolation.new(
              "idempotency_conflict", "Adjustment decision was already used with different input"
            )
          end
          replay_adjustment_decision!(
            request, actor_id:, decision:, expected_version:, idempotency_key:
          )
        rescue ActiveRecord::RecordNotFound
          raise Domain::Errors::RuleViolation.new(
            "concurrent_modification", "Adjustment decision could not be replayed safely"
          )
        end

        def replay_adjustment_decision!(request, actor_id:, decision:, expected_version:,
          idempotency_key:)
          expected_status = decision == "approve" ? "approved" : "rejected"
          unless request.status == expected_status && request.decided_by_actor_id == actor_id &&
              request.decision_idempotency_key == idempotency_key &&
              request.lock_version == expected_version + 1
            raise Domain::Errors::RuleViolation.new(
              "idempotency_conflict", "Adjustment decision was already used with different input"
            )
          end
          [ adjustment_view(request), true ]
        end

        def ensure_active!(account)
          return if account.status == "active"
          raise Domain::Errors::RuleViolation.new(
            "loyalty_account_frozen", "The Loyalty Account is frozen"
          )
        end

        def command_key(value)
          text = value.to_s
          raise_invalid! unless text.length.between?(16, 200) && text.match?(/\A[\x21-\x7E]+\z/)
          text
        end

        def required_text(value, maximum)
          text = value.to_s.strip
          raise_invalid! unless text.length.between?(1, maximum)
          text
        end

        def raise_invalid!
          raise Domain::Errors::RuleViolation.new("invalid_request", "Loyalty request is invalid")
        end

        def raise_not_found!
          raise Domain::Errors::RuleViolation.new("resource_not_found", "Loyalty resource was not found")
        end
      end
    end
  end
end
