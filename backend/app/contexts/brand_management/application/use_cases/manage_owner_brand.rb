module BrandManagement
  module Application
    module UseCases
      class ManageOwnerBrand
        Result = Contracts::OwnerBrandManagementResult
        OPERATIONS = %i[list_branches create_branch update_branch transition_branch].freeze

        def initialize(repository:, unit_of_work:, onboarding_registrar:, audit_log:,
          clock: -> { Time.current }, id_generator: -> { SecureRandom.uuid })
          @repository = repository
          @unit_of_work = unit_of_work
          @onboarding_registrar = onboarding_registrar
          @audit_log = audit_log
          @clock = clock
          @id_generator = id_generator
        end

        def call(operation:, context:, **input)
          return Result.failure("authentication_required") unless trusted_owner?(context)
          return Result.failure("unsupported_operation") unless OPERATIONS.include?(operation)

          normalized = normalize(operation, input).freeze
          payload = dispatch(
            operation:,
            owner_identity_id: context.owner_identity_id,
            brand_id: context.brand_id,
            input: normalized
          )
          return Result.failure("conflict") if payload == :stale
          return Result.failure("invalid_input") if payload == :invalid_transition

          payload ? Result.success(payload) : Result.failure("brand_management_denied")
        rescue ArgumentError, KeyError, TypeError
          Result.failure("invalid_input")
        rescue Errors::UnexpectedFailure
          Result.failure("brand_management_denied")
        end

        private

        attr_reader :repository, :unit_of_work, :onboarding_registrar, :audit_log,
          :clock, :id_generator

        def dispatch(operation:, owner_identity_id:, brand_id:, input:)
          case operation
          when :list_branches
            repository.list_branches(brand_id:)
          when :create_branch
            create_branch(owner_identity_id:, brand_id:, **input)
          when :update_branch
            update_branch(owner_identity_id:, brand_id:, **input)
          when :transition_branch
            transition_branch(owner_identity_id:, brand_id:, **input)
          end
        end

        def create_branch(owner_identity_id:, brand_id:, name:, timezone_name:)
          unit_of_work.call do
            next unless repository.lock_brand(brand_id:)

            payload = repository.create_branch(brand_id:, name:, timezone_name:)
            branch = payload.fetch(:branch)
            onboarding_registrar.register(
              branch_id: branch.fetch(:id),
              brand_id: branch.fetch(:brand_id),
              owner_identity_id:
            )
            append_event!(
              owner_identity_id:,
              action: "brand_management.branch.created",
              target_id: branch.fetch(:id),
              metadata: { brand_id: }
            )
            payload
          end
        end

        def transition_branch(owner_identity_id:, brand_id:, id:, status:, expected_version: nil)
          unit_of_work.call do
            payload = repository.transition_branch(brand_id:, id:, status:, expected_version:)
            next unless payload
            next payload if payload.is_a?(Symbol)

            append_event!(
              owner_identity_id:,
              action: "brand_management.branch.status_changed",
              target_id: payload.fetch(:branch).fetch(:id),
              metadata: { brand_id:, status: }
            )
            payload
          end
        end

        def update_branch(owner_identity_id:, brand_id:, id:, name:, timezone_name:, expected_version:)
          unit_of_work.call do
            payload = repository.update_branch(
              brand_id:, id:, name:, timezone_name:, expected_version:
            )
            next payload if payload.is_a?(Symbol)
            next unless payload

            append_event!(
              owner_identity_id:,
              action: "brand_management.branch.updated",
              target_id: payload.fetch(:branch).fetch(:id),
              metadata: { brand_id: }
            )
            payload
          end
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
            correlation_id: id_generator.call,
            policy_version: "brand-direct-v1",
            metadata:,
            occurred_at: now,
            recorded_at: now
          )
        end

        def trusted_owner?(context)
          Contracts::TrustedOwnerScope.trusted?(context)
        end

        def normalize(operation, input)
          case operation
          when :list_branches
            {}
          when :create_branch
            name = input.fetch(:name).to_s.strip.first(200)
            timezone = input.fetch(:timezone_name).to_s.strip.first(100)
            raise ArgumentError if name.empty? || timezone.empty?

            { name:, timezone_name: timezone }
          when :transition_branch
            id = input.fetch(:id).to_s
            status = input.fetch(:status).to_s
            raise ArgumentError unless Contracts::TrustedOwnerScope::UUID_PATTERN.match?(id)
            raise ArgumentError unless %w[active suspended closed].include?(status)

            expected_version = normalize_expected_version(input[:expected_version])
            { id:, status:, expected_version: }
          when :update_branch
            id = input.fetch(:id).to_s
            name = input.fetch(:name).to_s.strip.first(200)
            timezone = input.fetch(:timezone_name).to_s.strip.first(100)
            raise ArgumentError unless Contracts::TrustedOwnerScope::UUID_PATTERN.match?(id)
            raise ArgumentError if name.empty? || timezone.empty?

            expected_version = normalize_expected_version(input.fetch(:expected_version))
            { id:, name:, timezone_name: timezone, expected_version: }
          end
        end

        def normalize_expected_version(value)
          return if value.nil?
          raise ArgumentError unless value.is_a?(Integer) && value >= 0

          value
        end
      end
    end
  end
end
