module Api
  module V1
    class ApiAuthorizationRegistry
      Entry = Data.define(
        :controller_path,
        :action,
        :resource,
        :policy_name,
        :authentication,
        :authority_contract,
        :expected_capability,
        :capabilities_by_discriminator,
        :scope_required,
        :visibility_scope,
        :authority,
        :isolation,
        :public_reason
      ) do
        def protected? = public_reason.nil?

        def expected_capability_for(discriminator = nil)
          if capabilities_by_discriminator
            capabilities_by_discriminator.fetch(discriminator.to_s)
          else
            raise KeyError, "authorization discriminator is not allowed" unless discriminator.nil?

            expected_capability
          end
        end

        def policy_class
          raise KeyError, "public API ingress has no Pundit policy" unless protected?

          policy_name.constantize
        end
      end

      class << self
        def fetch(controller_path, action)
          entries.fetch([ controller_path.to_s, action.to_s ])
        end

        def entries
          @entries ||= load_entries.freeze
        end

        def reset_for_test!
          @entries = nil
        end

        private

        def load_entries
          document = YAML.safe_load_file(Rails.root.join("config/api_authorization.yml"))
          authority_contracts = document.fetch("authority_contracts")
          document.fetch("controllers").each_with_object({}) do |(controller_path, controller), result|
            controller.fetch("actions").each do |action, definition|
              key = [ controller_path, action ]
              raise KeyError, "duplicate API authorization entry: #{key.join("#")}" if result.key?(key)

              authentication = definition.fetch("authentication")
              expected_capability = capability_for(controller, action, definition)
              capabilities_by_discriminator = discriminator_capabilities_for(definition)
              validate_capability_contract!(
                controller_path:, action:, authentication:, expected_capability:,
                capabilities_by_discriminator:
              )
              result[key] = Entry.new(
                controller_path:,
                action:,
                resource: controller.fetch("resource"),
                policy_name: controller["policy"],
                authentication:,
                authority_contract: authority_contracts.fetch(authentication),
                expected_capability:,
                capabilities_by_discriminator:,
                scope_required: definition.fetch("scope", false) == true,
                visibility_scope: definition["visibility_scope"] || controller["visibility_scope"],
                authority: controller.fetch("authority"),
                isolation: controller.fetch("isolation"),
                public_reason: definition["public_reason"]
              ).freeze
            end
          end
        end

        def capability_for(controller, action, definition)
          return definition["capability"] if definition.key?("capability")
          return controller["capability"] if controller.key?("capability")

          matches = controller.fetch("capability_groups", {}).filter_map do |capability, actions|
            capability if Array(actions).map(&:to_s).include?(action.to_s)
          end
          raise KeyError, "multiple capability declarations for #{action}" if matches.length > 1

          matches.first
        end

        def discriminator_capabilities_for(definition)
          mapping = definition["capabilities_by_discriminator"]
          return unless mapping
          unless mapping.is_a?(Hash) && mapping.present? &&
              mapping.all? { |discriminator, capability| discriminator.present? && capability.present? }
            raise KeyError, "capabilities_by_discriminator must be a non-empty string mapping"
          end

          mapping.transform_keys(&:to_s).transform_values(&:to_s).freeze
        end

        def validate_capability_contract!(controller_path:, action:, authentication:, expected_capability:,
          capabilities_by_discriminator:)
          capability_authorization = %w[brand_authorization business_authorization].include?(authentication)
          capability_contracts = [ expected_capability, capabilities_by_discriminator ].compact
          return if capability_authorization == (capability_contracts.length == 1)

          raise KeyError,
            "#{controller_path}##{action} must #{capability_authorization ? '' : 'not '}declare exactly one capability contract"
        end
      end
    end
  end
end
