module Catalog
  module Application
    module UseCases
      class ExecuteCommercialMutation
        def initialize(
          unit_of_work:, mutation_boundary:, audit_gateway:, master_data:, modifiers:, prices:,
          branch_menu:
        )
          @unit_of_work = unit_of_work
          @mutation_boundary = mutation_boundary
          @audit_gateway = audit_gateway
          @master_data = master_data
          @modifiers = modifiers
          @prices = prices
          @branch_menu = branch_menu
        end

        def call(authorization:, operation:, scope:, arguments:, session_secret:)
          change = nil
          receipt = nil
          unit_of_work.call do |transaction|
            context_id = mutation_boundary.open(
              transaction:,
              authorization:,
              scope:,
              operation:,
              target_id: arguments[:id],
              session_secret:,
              replay_key: operation == :price_create ? arguments.dig(:attributes, :creation_request_id) : nil
            )
            change = dispatch(operation, authorization:, scope:, arguments:)
            replay = idempotent_replay?(change)
            evidence = mutation_boundary.evidence(transaction:, context_id:) unless replay
            validate_evidence!(evidence, change) if context_id && !replay
            receipt = if replay
              audit_gateway.find_receipt(transaction:, change:, authorization:)
            else
              audit_gateway.append(transaction:, change:, authorization:, scope:, evidence:)
            end
            mutation_boundary.complete(transaction:, context_id:, audit_receipt: receipt)
          end
          Contracts::CommercialMutationResult.new(change:, audit_receipt: receipt)
        end

        def cancel_price(
          authorization_resolver:, scope:, arguments:, session_secret:
        )
          change = nil
          receipt = nil
          unit_of_work.call do |transaction|
            context_id = nil
            cancellation = prices.cancel(
              authorization_resolver:,
              before_mutation: lambda do |operation:, authorization:|
                context_id = mutation_boundary.open(
                  transaction:,
                  authorization:,
                  scope:,
                  operation:,
                  target_id: arguments.fetch(:id),
                  session_secret:
                )
              end,
              scope:,
              **arguments
            )
            change = cancellation.change
            evidence = mutation_boundary.evidence(transaction:, context_id:)
            validate_evidence!(evidence, change) if context_id
            receipt = audit_gateway.append(
              transaction:,
              change:,
              authorization: cancellation.authorization,
              scope:,
              evidence:
            )
            mutation_boundary.complete(transaction:, context_id:, audit_receipt: receipt)
          end
          Contracts::CommercialMutationResult.new(change:, audit_receipt: receipt)
        end

        private

        attr_reader :unit_of_work, :mutation_boundary, :audit_gateway, :master_data, :modifiers,
          :prices, :branch_menu

        def dispatch(operation, authorization:, scope:, arguments:)
          case operation
          when :category_create
            master_data.create_category(authorization:, scope:, attributes: arguments.fetch(:attributes))
          when :category_update
            master_data.update_category(authorization:, scope:, **arguments)
          when :category_transition
            master_data.transition_category(authorization:, scope:, **arguments)
          when :product_create
            master_data.create_product(authorization:, scope:, attributes: arguments.fetch(:attributes))
          when :product_update
            master_data.update_product(authorization:, scope:, **arguments)
          when :variant_create
            master_data.create_variant(authorization:, scope:, attributes: arguments.fetch(:attributes))
          when :variant_update
            master_data.update_variant(authorization:, scope:, **arguments)
          when :variant_transition
            master_data.transition_variant(authorization:, scope:, **arguments)
          when :modifier_group_create
            modifiers.create_group(authorization:, scope:, attributes: arguments.fetch(:attributes))
          when :modifier_group_update
            modifiers.update_group(authorization:, scope:, **arguments)
          when :modifier_group_transition
            modifiers.transition_group(authorization:, scope:, **arguments)
          when :modifier_option_create
            modifiers.create_option(authorization:, scope:, attributes: arguments.fetch(:attributes))
          when :modifier_option_update
            modifiers.update_option(authorization:, scope:, **arguments)
          when :modifier_option_transition
            modifiers.transition_option(authorization:, scope:, **arguments)
          when :modifier_application_upsert
            modifiers.upsert_application(authorization:, scope:, attributes: arguments.fetch(:attributes))
          when :price_create
            prices.create(authorization:, scope:, attributes: arguments.fetch(:attributes))
          when :price_update
            prices.update(authorization:, scope:, **arguments)
          when :price_submit
            prices.submit(authorization:, scope:, **arguments)
          when :price_publish
            prices.publish(authorization:, scope:, **arguments)
          when :assortment_upsert
            branch_menu.upsert_assortment(
              authorization:,
              scope:,
              attributes: arguments.fetch(:attributes)
            )
          when :availability_transition
            branch_menu.change_availability(
              authorization:,
              scope:,
              attributes: arguments.fetch(:attributes)
            )
          when :menu_publish
            branch_menu.publish_menu(authorization:, scope:, **arguments)
          else
            raise Errors::UnauthorizedAdministration
          end
        end

        def idempotent_replay?(change)
          change.operation == OperationRegistry.fetch(:price_create).code &&
            change.before_state == change.after_state
        end

        def validate_evidence!(evidence, change)
          return if evidence && evidence.operation == change.operation &&
            evidence.target_type == change.target_type && evidence.target_id == change.target_id

          raise Errors::RuntimeSecurityControlFailure
        end
      end
    end
  end
end
