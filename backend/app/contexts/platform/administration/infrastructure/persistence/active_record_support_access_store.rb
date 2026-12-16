module Platform
  module Administration
    module Infrastructure
      module Persistence
        class ActiveRecordSupportAccessStore
          include Application::Ports::SupportAccessStore

          def open_count
            SupportAccessGrantRecord.where(status: %w[requested approved active]).count
          end

          def list(brand_id: nil, status: nil, limit: 200)
            scope = SupportAccessGrantRecord.order(created_at: :desc)
            scope = scope.where(brand_id:) if brand_id
            scope = scope.where(status:) if status
            scope.limit(limit).map { |record| snapshot(record) }
          end

          def create(attributes:)
            snapshot(SupportAccessGrantRecord.create!(attributes))
          end

          def approve(id:, brand_id:, membership_id:, now:)
            record = SupportAccessGrantRecord.lock.find_by(id:, brand_id:, status: "requested")
            return unless record&.expires_at && record.expires_at > now

            record.update!(
              status: "approved",
              approved_by_owner_brand_assignment_id: membership_id,
              approved_at: now
            )
            snapshot(record)
          end

          def activate(id:, now:)
            record = SupportAccessGrantRecord.lock.find_by(id:, status: "approved")
            return unless record&.approved_by_owner_brand_assignment_id && record.expires_at > now

            record.update!(status: "active", activated_at: [ now, record.starts_at ].max)
            snapshot(record)
          end

          def revoke(id:, brand_id: nil, reason:, now:)
            scope = SupportAccessGrantRecord.lock.where(id:)
            scope = scope.where(brand_id:) if brand_id
            record = scope.first
            return unless record
            return if %w[expired revoked denied].include?(record.status)

            record.update!(status: "revoked", revoked_at: now, revocation_reason: reason)
            snapshot(record)
          end

          def expire(now:)
            SupportAccessGrantRecord.where(status: %w[requested approved active])
              .where("expires_at <= ?", now)
              .update_all(status: "expired", updated_at: now)
          end

          private

          def snapshot(record)
            Application::Contracts::SupportAccessSnapshot.new(
              id: record.id,
              brand_id: record.brand_id,
              status: record.status,
              business_justification: record.business_justification,
              scope: record.scope.to_h.freeze,
              read_only: record.read_only,
              starts_at: record.starts_at,
              expires_at: record.expires_at,
              approved_by_owner_brand_assignment_id: record.approved_by_owner_brand_assignment_id,
              approved_at: record.approved_at,
              activated_at: record.activated_at,
              revoked_at: record.revoked_at,
              revocation_reason: record.revocation_reason,
              created_at: record.created_at
            )
          end
        end
      end
    end
  end
end
