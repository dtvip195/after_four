module Identity
  module Application
    module UseCases
      class ManageOwnerEmployees
        Result = Contracts::PrivilegedAuthenticationResult
        OPERATIONS = %i[list_employees create_employee update_employee].freeze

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
          return Result.failure("employee_conflict") if payload == :stale
          return Result.failure("employee_invalid_transition") if payload == :invalid_transition
          return Result.failure("employee_invalid_input") if payload == :invalid_input

          payload ? Result.success(payload) : Result.failure("employee_management_denied")
        rescue Identity::Application::Ports::OwnerEmployeeDirectory::ScopeViolation
          Result.failure("employee_management_denied")
        rescue ArgumentError, KeyError, TypeError
          Result.failure("employee_invalid_input")
        end

        private

        attr_reader :repository

        def trusted_owner?(context)
          Contracts::TrustedOwnerContext.trusted?(context) &&
            context.brand_id.present? && context.owner_brand_assignment_id.present?
        end

        def normalize(operation, input)
          case operation
          when :list_employees
            {}
          when :create_employee
            profile_input(input, include_credentials: true)
          when :update_employee
            employee_id = input.fetch(:id).to_s
            expected_version = normalize_expected_version(input.fetch(:expected_version))
            raise ArgumentError unless Contracts::SafeFailureReference.valid_value?(employee_id)

            profile_input(input, include_credentials: false).merge(
              id: employee_id,
              expected_version:
            )
          end
        end

        def profile_input(input, include_credentials:)
          employee_code = input.fetch(:employee_code).to_s.strip
          display_name = input.fetch(:display_name).to_s.strip.first(120)
          phone = optional_text(input[:phone], 20)
          national_id = optional_text(input[:national_id], 24)
          date_of_birth = optional_date(input[:date_of_birth])
          gender = optional_enum(input[:gender], %w[male female other])
          address = optional_text(input[:address], 500)
          province_city = optional_text(input[:province_city], 100)
          district = optional_text(input[:district], 100)
          ward = optional_text(input[:ward], 100)
          note = optional_text(input[:note], 500)
          employee_type = input.fetch(:employee_type).to_s
          status = (input[:status] || "active").to_s
          assignments = normalize_assignments(input[:assignments])

          raise ArgumentError unless employee_code.match?(/\A[A-Za-z0-9][A-Za-z0-9._-]{2,99}\z/)
          raise ArgumentError if display_name.empty?
          raise ArgumentError unless %w[manager staff].include?(employee_type)
          raise ArgumentError unless %w[active suspended deactivated].include?(status)

          result = {
            employee_code:,
            display_name:,
            phone:,
            national_id:,
            date_of_birth:,
            gender:,
            address:,
            province_city:,
            district:,
            ward:,
            note:,
            employee_type:,
            status:,
            assignments:
          }
          return result unless include_credentials

          password = input.fetch(:password).to_s.unicode_normalize(:nfc)
          confirmation = input.fetch(:password_confirmation).to_s.unicode_normalize(:nfc)
          raise ArgumentError unless password == confirmation && password.length.between?(12, 128)

          result.merge(password:)
        end

        def normalize_assignments(value)
          Array(value).map do |entry|
            item = entry.respond_to?(:fetch) ? entry : raise(TypeError)
            branch_id = item.fetch(:branch_id) { item.fetch("branch_id") }.to_s
            revision_id = item.fetch(:permission_profile_revision_id) {
              item.fetch("permission_profile_revision_id")
            }.to_s
            raise ArgumentError unless Contracts::SafeFailureReference.valid_value?(branch_id)
            raise ArgumentError unless Contracts::SafeFailureReference.valid_value?(revision_id)

            { branch_id:, permission_profile_revision_id: revision_id }
          end.uniq { |assignment| assignment[:branch_id] }
        end

        def optional_text(value, maximum)
          return nil if value.nil?

          normalized = value.to_s.strip.first(maximum)
          normalized.empty? ? nil : normalized
        end

        def optional_date(value)
          return nil if value.nil? || value.to_s.strip.empty?

          Date.iso8601(value.to_s)
        rescue Date::Error
          raise ArgumentError
        end

        def optional_enum(value, allowed)
          return nil if value.nil? || value.to_s.strip.empty?

          normalized = value.to_s
          raise ArgumentError unless allowed.include?(normalized)

          normalized
        end

        def normalize_expected_version(value)
          raise ArgumentError unless value.is_a?(Integer) && value >= 0

          value
        end
      end
    end
  end
end
