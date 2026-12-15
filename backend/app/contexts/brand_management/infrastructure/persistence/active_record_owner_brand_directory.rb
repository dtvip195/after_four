module BrandManagement
  module Infrastructure
    module Persistence
      class ActiveRecordOwnerBrandDirectory
        include Application::Ports::OwnerBrandDirectory

        Branch = BranchRecord
        Brand = BrandRecord
        OperationalTenant = OperationalTenantRecord
        def initialize(audit_log:, onboarding_registrar:, clock: -> { Time.current })
          @audit_log = audit_log
          @onboarding_registrar = onboarding_registrar
          @clock = clock
        end

        def call(operation:, owner_identity_id:, brand_id:, input:)
          public_send(operation, owner_identity_id:, brand_id:, **input)
        rescue ActiveRecord::ActiveRecordError
          nil
        end

        def list_branches(owner_identity_id:, brand_id:)
          { branches: Branch.where(brand_id:).order(:name).map { |branch| snapshot(branch) } }
        end

        def dashboard_summary(owner_identity_id:, brand_id:)
          brand = Brand.find_by(id: brand_id)
          return unless brand

          scope = Branch.where(brand_id:)
          status_counts = scope.group(:platform_status).count
          {
            brand: {
              id: brand.id,
              name: brand.name,
              slug: brand.slug,
              status: brand.platform_status
            },
            branches: {
              total: status_counts.values.sum,
              active: status_counts.fetch("active", 0),
              suspended: status_counts.fetch("suspended", 0),
              closed: status_counts.fetch("closed", 0),
              items: scope.order(:name).limit(12).map { |branch| snapshot(branch) }
            }
          }
        end

        def create_branch(owner_identity_id:, brand_id:, name:, timezone_name:)
          branch = Branch.transaction do
            brand = Brand.lock.find(brand_id)
            operational_tenant = OperationalTenant.for_brand!(
              brand_id: brand.id,
              brand_name: brand.name
            )
            created = Branch.create!(
              brand_id:,
              organization_id: operational_tenant.id,
              name:,
              timezone_name:,
              platform_status: "suspended"
            )
            onboarding_registrar.register(branch: created, owner_identity_id:)
            append_event!(
              owner_identity_id:,
              action: "brand_management.branch.created",
              target_id: created.id,
              metadata: { brand_id: }
            )
            created
          end
          { branch: snapshot(branch) }
        end

        def transition_branch(owner_identity_id:, brand_id:, id:, status:)
          branch = Branch.transaction do
            current = Branch.lock.find_by(id:, brand_id:)
            break nil unless current

            current.update!(platform_status: status)
            append_event!(
              owner_identity_id:,
              action: "brand_management.branch.status_changed",
              target_id: current.id,
              metadata: { brand_id:, status: }
            )
            current
          end
          return unless branch

          { branch: snapshot(branch) }
        end

        private

        attr_reader :audit_log, :onboarding_registrar, :clock

        def snapshot(branch)
          {
            id: branch.id,
            brand_id: branch.brand_id,
            name: branch.name,
            timezone_name: branch.timezone_name,
            status: branch.platform_status,
            created_at: branch.created_at,
            updated_at: branch.updated_at
          }
        end

        def append_event!(owner_identity_id:, action:, target_id:, metadata:)
          now = clock.call.utc
          audit_log.append!(
            actor_type: "brand_owner",
            actor_id: owner_identity_id,
            action:,
            target_type: "branch",
            target_id:,
            outcome: "succeeded",
            correlation_id: SecureRandom.uuid,
            policy_version: "brand-direct-v1",
            metadata:,
            occurred_at: now,
            recorded_at: now
          )
        end
      end
    end
  end
end
