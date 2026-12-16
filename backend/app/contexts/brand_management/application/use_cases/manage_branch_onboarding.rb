module BrandManagement
  module Application
    module UseCases
      class ManageBranchOnboarding
        REQUIRED_SETTINGS = %w[service_mode opening_time closing_time].freeze
        MANAGER_ASSIGNMENT_STATUSES = %w[configuring ready suspended].freeze

        def initialize(repository:, directory:, manager_assignment_readiness:, catalog_readiness:)
          @repository = repository
          @directory = directory
          @manager_assignment_readiness = manager_assignment_readiness
          @catalog_readiness = catalog_readiness
        end

        def create(branch_id:, brand_id:, actor_type:, actor_id:, now: Time.current)
          validate_actor_type!(actor_type)
          profile = repository.create(
            id: SecureRandom.uuid,
            branch_id:,
            brand_id:,
            onboarding_status: "configuring",
            prerequisites: default_prerequisites,
            operational_settings: {},
            created_by_actor_type: actor_type,
            created_by_actor_id: actor_id,
            updated_by_actor_type: actor_type,
            updated_by_actor_id: actor_id,
            created_at: now,
            updated_at: now
          )
          view(profile)
        end

        def list(brand_id:)
          repository.list(brand_id:).map { |profile| refresh_view(profile) }
        end

        def manager_assignment_allowed?(branch_id:, brand_id:)
          profile = repository.find(branch_id:, brand_id:)
          profile && MANAGER_ASSIGNMENT_STATUSES.include?(profile.onboarding_status)
        end

        def configure(branch_id:, brand_id:, actor_type:, actor_id:, settings:, expected_version:,
          now: Time.current)
          validate_actor_type!(actor_type)
          profile = profile!(branch_id:, brand_id:, expected_version:)
          allowed = settings.stringify_keys.slice(*REQUIRED_SETTINGS)
          unless allowed.keys.sort == REQUIRED_SETTINGS.sort &&
              allowed.values.all? { |value| value.to_s.strip.present? && value.to_s.length <= 80 }
            raise ArgumentError, "Branch operating settings are incomplete"
          end
          prerequisites = evaluate_prerequisites(profile, settings: allowed)
          updated = repository.update(
            id: profile.id,
            expected_version: profile.lock_version,
            attributes: {
              onboarding_status: prerequisites.values.all? ? "ready" : "configuring",
              operational_settings: allowed,
              prerequisites:,
              updated_by_actor_type: actor_type,
              updated_by_actor_id: actor_id,
              updated_at: now
            }
          )
          view(updated)
        end

        def activate(branch_id:, brand_id:, actor_type:, actor_id:, expected_version:, now: Time.current)
          validate_actor_type!(actor_type)
          profile = profile!(branch_id:, brand_id:, expected_version:)
          prerequisites = evaluate_prerequisites(profile, settings: profile.operational_settings)
          unless prerequisites.values.all?
            raise ArgumentError, "Branch onboarding prerequisites are not satisfied"
          end

          directory.transition_branch(id: profile.branch_id, status: "active")
          updated = repository.update(
            id: profile.id,
            expected_version: profile.lock_version,
            attributes: {
              onboarding_status: "active",
              prerequisites:,
              activated_at: now,
              suspended_at: nil,
              updated_by_actor_type: actor_type,
              updated_by_actor_id: actor_id,
              updated_at: now
            }
          )
          view(updated)
        end

        def suspend(branch_id:, brand_id:, actor_type:, actor_id:, expected_version:, now: Time.current)
          validate_actor_type!(actor_type)
          profile = profile!(branch_id:, brand_id:, expected_version:)
          directory.transition_branch(id: profile.branch_id, status: "suspended")
          updated = repository.update(
            id: profile.id,
            expected_version: profile.lock_version,
            attributes: {
              onboarding_status: "suspended",
              suspended_at: now,
              updated_by_actor_type: actor_type,
              updated_by_actor_id: actor_id,
              updated_at: now
            }
          )
          view(updated)
        end

        private

        attr_reader :repository, :directory, :manager_assignment_readiness, :catalog_readiness

        def profile!(branch_id:, brand_id:, expected_version:)
          profile = repository.find(branch_id:, brand_id:, lock: true)
          raise KeyError, "Branch onboarding profile not found" unless profile
          raise ArgumentError, "Branch onboarding profile changed" unless
            profile.lock_version == Integer(expected_version)

          profile
        end

        def refresh_view(profile)
          prerequisites = evaluate_prerequisites(profile, settings: profile.operational_settings)
          view(profile).merge(prerequisites:, ready: prerequisites.values.all?)
        end

        def evaluate_prerequisites(profile, settings:)
          {
            "operational_settings_configured" =>
              REQUIRED_SETTINGS.all? { |key| settings[key].to_s.present? },
            "manager_assigned" => manager_assignment_readiness.assigned?(
              brand_id: profile.brand_id,
              branch_id: profile.branch_id
            ),
            "catalog_published" => catalog_readiness.published?(
              brand_id: profile.brand_id,
              branch_id: profile.branch_id
            ),
            "local_availability_configured" => catalog_readiness.availability_configured?(
              brand_id: profile.brand_id,
              branch_id: profile.branch_id
            )
          }
        end

        def default_prerequisites
          {
            "operational_settings_configured" => false,
            "manager_assigned" => false,
            "catalog_published" => false,
            "local_availability_configured" => false
          }
        end

        def validate_actor_type!(value)
          return if %w[brand_owner platform_root].include?(value)

          raise ArgumentError, "Unsupported Branch onboarding actor"
        end

        def view(profile)
          {
            id: profile.id,
            branch_id: profile.branch_id,
            brand_id: profile.brand_id,
            onboarding_status: profile.onboarding_status,
            prerequisites: profile.prerequisites,
            operational_settings: profile.operational_settings,
            activated_at: profile.activated_at,
            suspended_at: profile.suspended_at,
            version: profile.lock_version,
            ready: profile.prerequisites.values.all?
          }
        end
      end
    end
  end
end
