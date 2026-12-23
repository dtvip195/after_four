module Identity
  module Application
    module UseCases
      class ManageOwnerWorkforceAccounts
        Result = Contracts::PrivilegedAuthenticationResult
        OPERATIONS = %i[list_accounts create_account transition_account].freeze

        def initialize(repository:)
          @repository = repository
        end

        def call(operation:, context:, **input)
          return Result.failure("authentication_required") unless trusted_owner?(context)
          return Result.failure("unsupported_operation") unless OPERATIONS.include?(operation)

          normalized = normalize(operation, input)
          payload = repository.call(
            operation:,
            owner_identity_id: context.owner_identity_id,
            brand_id: context.brand_id,
            input: normalized.freeze
          )
          return Result.failure("conflict") if payload == :stale
          return Result.failure("invalid_input") if payload == :invalid_transition

          payload ? Result.success(payload) : Result.failure("workforce_management_denied")
        rescue ArgumentError, KeyError, TypeError
          Result.failure("invalid_input")
        end

        private

        attr_reader :repository

        def trusted_owner?(context)
          Contracts::TrustedOwnerContext.trusted?(context) &&
            context.brand_id.present? && context.owner_brand_assignment_id.present?
        end

        def normalize(operation, input)
          case operation
          when :list_accounts
            {}
          when :create_account
            account_id = input.fetch(:account_id).to_s.strip
            account_name = input.fetch(:account_name).to_s.strip.first(120)
            classification = input.fetch(:classification).to_s
            password = input.fetch(:password).to_s.unicode_normalize(:nfc)
            confirmation = input.fetch(:password_confirmation).to_s.unicode_normalize(:nfc)
            raise ArgumentError unless account_id.match?(/\A[A-Za-z0-9][A-Za-z0-9._-]{2,99}\z/)
            raise ArgumentError if account_name.empty?
            raise ArgumentError unless %w[manager staff].include?(classification)
            raise ArgumentError unless password == confirmation && password.length.between?(12, 128)

            { account_id:, account_name:, classification:, password: }
          when :transition_account
            id = input.fetch(:id).to_s
            status = input.fetch(:status).to_s
            raise ArgumentError unless Contracts::SafeFailureReference.valid_value?(id)
            raise ArgumentError unless %w[active suspended deactivated].include?(status)

            expected_version = normalize_expected_version(input[:expected_version])
            { id:, status:, expected_version: }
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
