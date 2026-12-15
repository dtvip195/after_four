module AccessControl
  module Domain
    module Policies
      class EffectivePermissionPolicy
        Decision = Data.define(:allowed, :reason) do
          def allowed?
            allowed
          end
        end

        def call(capability_codes:, report_grants:, capability_code:, report_request:,
          current_branch_id:, assigned_branch_ids:, brand_branch_ids:)
          return Decision.new(false, :unknown_capability) unless PermissionCatalogue.capability?(capability_code)
          unless Array(capability_codes).map(&:to_s).include?(capability_code)
            return Decision.new(false, :capability_not_granted)
          end
          return Decision.new(true, :explicit_capability) unless report_request

          request = normalized_report_request(report_request)
          return Decision.new(false, :invalid_report_request) unless request

          matching = Array(report_grants).any? do |grant|
            report_category_allowed?(grant_value(grant, :report_category), request.fetch(:report_category)) &&
              grant_value(grant, :period_scope) == request.fetch(:period_scope) &&
              branch_allowed?(
                scope: grant_value(grant, :branch_scope),
                requested_branch_id: request.fetch(:branch_id),
                current_branch_id: current_branch_id.to_s,
                assigned_branch_ids: Array(assigned_branch_ids).map(&:to_s),
                brand_branch_ids: Array(brand_branch_ids).map(&:to_s)
              )
          end
          matching ? Decision.new(true, :explicit_report_dimensions) :
            Decision.new(false, :report_dimension_denied)
        end

        private

        def normalized_report_request(value)
          category = grant_value(value, :report_category)
          period = grant_value(value, :period_scope)
          branch_id = grant_value(value, :branch_id)
          return unless PermissionCatalogue::REPORT_CATEGORIES.include?(category)
          return unless category != "all"
          return unless PermissionCatalogue::PERIOD_SCOPES.include?(period)
          return if branch_id.empty?

          { report_category: category, period_scope: period, branch_id: branch_id }
        end

        def grant_value(value, key)
          if value.respond_to?(key)
            value.public_send(key).to_s
          elsif value.respond_to?(:fetch)
            value.fetch(key) { value.fetch(key.to_s, "") }.to_s
          else
            ""
          end
        end

        def report_category_allowed?(granted, requested)
          granted == "all" || granted == requested
        end

        def branch_allowed?(scope:, requested_branch_id:, current_branch_id:,
          assigned_branch_ids:, brand_branch_ids:)
          case scope
          when "current_branch"
            requested_branch_id == current_branch_id
          when "assigned_branches"
            assigned_branch_ids.include?(requested_branch_id)
          when "all_brand_branches"
            brand_branch_ids.include?(requested_branch_id)
          else
            false
          end
        end
      end
    end
  end
end
