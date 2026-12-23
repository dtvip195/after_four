module Identity
  module Infrastructure
    module Persistence
      class ActiveRecordOwnerWorkforceAccounts
        include Application::Ports::OwnerWorkforceAccounts

        OwnerAssignment = OwnerBrandAssignmentRecord
        User = UserRecord

        def initialize(audit_log:, brand_directory:, clock: -> { Time.current })
          @audit_log = audit_log
          @brand_directory = brand_directory
          @clock = clock
        end

        def call(operation:, owner_identity_id:, brand_id:, input:)
          return unless OwnerAssignment.exists?(owner_identity_id:, brand_id:, status: "active")

          public_send(operation, owner_identity_id:, brand_id:, **input)
        rescue ActiveRecord::ActiveRecordError
          nil
        end

        def list_accounts(owner_identity_id:, brand_id:)
          { accounts: User.where(brand_id:).order(:account_name).map { |user| snapshot(user) } }
        end

        def dashboard_summary(owner_identity_id:, brand_id:)
          scope = User.where(brand_id:)
          classification_counts = scope.group(:classification).count
          status_counts = scope.group(:status).count
          {
            workforce: {
              total: classification_counts.values.sum,
              managers: classification_counts.fetch("manager", 0),
              staff: classification_counts.fetch("staff", 0),
              active: status_counts.fetch("active", 0),
              inactive: status_counts.fetch("inactive", 0)
            }
          }
        end

        def create_account(owner_identity_id:, brand_id:, account_id:, account_name:,
          classification:, password:)
          user = User.transaction do
            raise ActiveRecord::RecordNotFound unless
              brand_directory.resolve_active(identifier: brand_id, lock: true)
            created = User.create!(
              brand_id:,
              username: account_id,
              account_name:,
              classification:,
              password:,
              password_confirmation: password,
              status: "active"
            )
            append_event!(
              owner_identity_id:,
              action: "identity.workforce_account.created",
              target_id: created.id,
              metadata: { brand_id:, classification: }
            )
            created
          end
          { account: snapshot(user) }
        end

        def transition_account(owner_identity_id:, brand_id:, id:, status:, expected_version: nil)
          user = User.transaction do
            current = User.lock.find_by(id:, brand_id:)
            break nil unless current
            break :stale if expected_version && current.lock_version != expected_version
            break :invalid_transition unless Domain::Policies::WorkforceAccountLifecyclePolicy.new.transition_allowed?(
              from: current.status, to: status
            )

            if current.status != status
              transition_time = clock.call.utc
              current.update!(status:, security_version: current.security_version + 1)
              current.authentication_sessions.where(revoked_at: nil).update_all(
                revoked_at: transition_time,
                revocation_reason: "account_status_changed",
                updated_at: transition_time
              )
            end
            append_event!(
              owner_identity_id:,
              action: "identity.workforce_account.status_changed",
              target_id: current.id,
              metadata: { brand_id:, status: }
            )
            current
          end
          return user if user.is_a?(Symbol)
          return unless user

          { account: snapshot(user) }
        end

        private

        attr_reader :audit_log, :brand_directory, :clock

        def snapshot(user)
          {
            id: user.id,
            brand_id: user.brand_id,
            account_id: user.username,
            account_name: user.account_name,
            classification: user.classification,
            status: user.status,
            version: user.lock_version,
            created_at: user.created_at,
            updated_at: user.updated_at
          }
        end

        def append_event!(owner_identity_id:, action:, target_id:, metadata:)
          now = clock.call.utc
          audit_log.append!(
            actor_type: "brand_owner",
            actor_id: owner_identity_id,
            action:,
            target_type: "workforce_account",
            target_id:,
            outcome: "succeeded",
            correlation_id: SecureRandom.uuid,
            policy_version: "brand-workforce-accounts-v1",
            metadata:,
            occurred_at: now,
            recorded_at: now
          )
        end
      end
    end
  end
end
