module BrandManagement
  module Application
    module UseCases
      class ManageOwnerBrand
        Result = Contracts::OwnerBrandManagementResult
        OPERATIONS = %i[list_branches create_branch transition_branch].freeze

        def initialize(repository:)
          @repository = repository
        end

        def call(operation:, context:, **input)
          return Result.failure("authentication_required") unless trusted_owner?(context)
          return Result.failure("unsupported_operation") unless OPERATIONS.include?(operation)

          payload = repository.call(
            operation:,
            owner_identity_id: context.owner_identity_id,
            brand_id: context.brand_id,
            input: normalize(operation, input).freeze
          )
          payload ? Result.success(payload) : Result.failure("brand_management_denied")
        rescue ArgumentError, KeyError, TypeError
          Result.failure("invalid_input")
        end

        private

        attr_reader :repository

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

            { id:, status: }
          end
        end
      end
    end
  end
end
