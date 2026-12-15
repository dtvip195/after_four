module AccessControl
  module Application
    module UseCases
      class ManagePermissionSettings
        Result = Contracts::PermissionSettingsResult
        MUTATIONS = %i[
          create_profile create_revision publish_revision archive_profile
          assign_account end_assignment
        ].freeze
        OPERATIONS = (MUTATIONS + %i[catalogue list_profiles list_assignments directory]).freeze

        def initialize(repository:)
          @repository = repository
        end

        def call(operation:, context:, **input)
          return Result.failure("authentication_required") unless trusted_owner?(context)
          return Result.failure("unsupported_operation") unless OPERATIONS.include?(operation)

          assignment = repository.active_brand_for(owner_identity_id: context.owner_identity_id)
          return Result.failure("active_brand_membership_required") unless assignment

          if operation == :catalogue
            return Result.success(
              capabilities: Domain::PermissionCatalogue.grouped,
              report_categories: Domain::PermissionCatalogue::REPORT_CATEGORIES,
              period_scopes: Domain::PermissionCatalogue::PERIOD_SCOPES,
              branch_scopes: Domain::PermissionCatalogue::BRANCH_SCOPES
            )
          end

          normalized = normalize_input(operation, input)
          return Result.failure("invalid_permission_settings_input") unless normalized

          payload = repository.call(
            operation:,
            owner_identity_id: context.owner_identity_id,
            brand_id: assignment.fetch(:brand_id),
            input: normalized.freeze
          )
          payload ? Result.success(payload) : Result.failure("permission_settings_denied")
        rescue Errors::RepositoryFailure
          Result.failure("permission_settings_denied")
        end

        private

        attr_reader :repository

        def trusted_owner?(context)
          Identity::Application::Contracts::TrustedOwnerContext.trusted?(context)
        end

        def normalize_input(operation, input)
          case operation
          when :create_profile, :create_revision
            normalize_revision_input(input)
          when :publish_revision
            canonical_ids(input, :profile_id, :revision_id)
          when :archive_profile
            canonical_ids(input, :profile_id)
          when :assign_account
            canonical_ids(input, :user_id, :branch_id, :permission_profile_revision_id)
          when :end_assignment
            canonical_ids(input, :membership_id).merge(reason: normalized_reason(input[:reason]))
          when :list_profiles, :list_assignments, :directory
            {}
          end
        rescue KeyError, TypeError
          nil
        end

        def normalize_revision_input(input)
          name = input[:name].to_s.strip.first(120)
          description = input[:description].to_s.strip.first(2_000)
          return if name.empty? || description.empty?

          capabilities = Array(input[:capability_codes]).map(&:to_s).uniq.sort
          return unless capabilities.all? { |code| Domain::PermissionCatalogue.capability?(code) }

          report_grants = Array(input[:report_grants]).map do |grant|
            normalized_report_grant(grant)
          end
          return if report_grants.any?(&:nil?)

          payload = {
            name:,
            description:,
            capability_codes: capabilities,
            report_grants: report_grants.uniq
          }
          if input[:profile_id]
            payload.merge!(canonical_ids(input, :profile_id))
          end
          payload
        end

        def normalized_report_grant(grant)
          category = fetch_value(grant, :report_category)
          period = fetch_value(grant, :period_scope)
          scope = fetch_value(grant, :branch_scope)
          return unless Domain::PermissionCatalogue::REPORT_CATEGORIES.include?(category)
          return unless Domain::PermissionCatalogue::PERIOD_SCOPES.include?(period)
          return unless Domain::PermissionCatalogue::BRANCH_SCOPES.include?(scope)

          { report_category: category, period_scope: period, branch_scope: scope }
        end

        def fetch_value(value, key)
          if value.respond_to?(:fetch)
            value.fetch(key) { value.fetch(key.to_s) }.to_s
          else
            raise TypeError
          end
        end

        def canonical_ids(input, *keys)
          keys.to_h do |key|
            value = input.fetch(key).to_s
            raise TypeError unless Identity::Application::Contracts::SafeFailureReference.valid_value?(value)

            [ key, value ]
          end
        end

        def normalized_reason(value)
          value.to_s.strip.first(160).presence || "Removed by Brand Owner"
        end
      end
    end
  end
end
