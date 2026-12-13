module Inventory
  module Application
    module UseCases
      class InventoryOperations
        Result = Data.define(:data, :replayed)

        OPERATION_FOR = {
          dashboard: :read,
          create_material: :manage,
          create_supplier: :manage,
          create_recipe: :manage,
          submit_recipe: :manage,
          approve_recipe: :approve,
          activate_recipe: :approve,
          receive_goods: :record,
          create_stocktake: :record,
          post_stocktake: :approve,
          record_waste: :record,
          cost_report: :cost_read
        }.freeze

        def initialize(repository:, sales_cost_projection:, clock:, id_generator:)
          @repository = repository
          @sales_cost_projection = sales_cost_projection
          @clock = clock
          @id_generator = id_generator
        end

        def dashboard(
          authorization:, from: nil, to: nil, movement_cursor: nil, movement_limit: nil
        )
          authorize!(authorization, :read)
          Result.new(
            data: repository.dashboard(
              organization_id: authorization.organization_id,
              branch_id: authorization.branch_id,
              from: from,
              to: to,
              movement_cursor: movement_cursor,
              movement_limit: movement_limit
            ),
            replayed: false
          )
        end

        def cost_report(authorization:, from: nil, to: nil)
          authorize!(authorization, :cost_read)
          scope = {
            organization_id: authorization.organization_id,
            branch_id: authorization.branch_id,
            from: from,
            to: to
          }
          inventory = repository.cost_report(**scope)
          sales = sales_cost_projection.report(
            branch_id: authorization.branch_id,
            consumption_facts: repository.consumption_sales_facts(**scope),
            as_of: report_time(to),
            current: to.nil?
          )
          Result.new(
            data: Domain::ManagementCostReport.build(inventory: inventory, sales: sales),
            replayed: false
          )
        end

        def create_material(authorization:, attributes:, idempotency_key:)
          command(:manage, authorization) do
            repository.create_material(
              organization_id: authorization.organization_id,
              branch_id: authorization.branch_id,
              actor_id: authorization.actor_id,
              id: id_generator.call,
              attributes: attributes,
              idempotency_key: key(idempotency_key),
              now: clock.call.to_time.utc
            )
          end
        end

        def create_supplier(authorization:, attributes:, idempotency_key:)
          command(:manage, authorization) do
            repository.create_supplier(
              organization_id: authorization.organization_id,
              branch_id: authorization.branch_id,
              actor_id: authorization.actor_id,
              id: id_generator.call,
              attributes: attributes,
              idempotency_key: key(idempotency_key),
              now: clock.call.to_time.utc
            )
          end
        end

        def create_recipe(authorization:, attributes:, idempotency_key:)
          command(:manage, authorization) do
            repository.create_recipe(
              organization_id: authorization.organization_id,
              branch_id: authorization.branch_id,
              actor_id: authorization.actor_id,
              id: id_generator.call,
              component_ids: -> { id_generator.call },
              attributes: attributes,
              idempotency_key: key(idempotency_key),
              now: clock.call.to_time.utc
            )
          end
        end

        def transition_recipe(
          authorization:, recipe_id:, transition:, expected_version:, effective_at: nil,
          idempotency_key:
        )
          required_operation = %i[approve activate].include?(transition) ? :approve : :manage
          command(required_operation, authorization) do
            repository.transition_recipe(
              organization_id: authorization.organization_id,
              branch_id: authorization.branch_id,
              actor_id: authorization.actor_id,
              recipe_id: recipe_id,
              transition: transition,
              expected_version: expected_version,
              effective_at: effective_at,
              idempotency_key: key(idempotency_key),
              now: clock.call.to_time.utc
            )
          end
        end

        def receive_goods(authorization:, attributes:, idempotency_key:)
          command(:record, authorization) do
            repository.receive_goods(
              organization_id: authorization.organization_id,
              branch_id: authorization.branch_id,
              actor_id: authorization.actor_id,
              receipt_id: id_generator.call,
              line_ids: -> { id_generator.call },
              movement_ids: -> { id_generator.call },
              attributes: attributes,
              idempotency_key: key(idempotency_key),
              now: clock.call.to_time.utc
            )
          end
        end

        def create_stocktake(authorization:, attributes:, idempotency_key:)
          command(:record, authorization) do
            repository.create_stocktake(
              organization_id: authorization.organization_id,
              branch_id: authorization.branch_id,
              actor_id: authorization.actor_id,
              stocktake_id: id_generator.call,
              line_ids: -> { id_generator.call },
              attributes: attributes,
              idempotency_key: key(idempotency_key),
              now: clock.call.to_time.utc
            )
          end
        end

        def post_stocktake(
          authorization:, stocktake_id:, reason:, expected_version:, idempotency_key:
        )
          command(:approve, authorization) do
            repository.post_stocktake(
              organization_id: authorization.organization_id,
              branch_id: authorization.branch_id,
              actor_id: authorization.actor_id,
              stocktake_id: stocktake_id,
              reason: reason,
              expected_version: expected_version,
              movement_ids: -> { id_generator.call },
              idempotency_key: key(idempotency_key),
              now: clock.call.to_time.utc
            )
          end
        end

        def record_waste(authorization:, attributes:, idempotency_key:)
          command(:record, authorization) do
            repository.record_waste(
              organization_id: authorization.organization_id,
              branch_id: authorization.branch_id,
              actor_id: authorization.actor_id,
              waste_id: id_generator.call,
              movement_id: id_generator.call,
              attributes: attributes,
              idempotency_key: key(idempotency_key),
              now: clock.call.to_time.utc
            )
          end
        end

        private

        attr_reader :repository, :sales_cost_projection, :clock, :id_generator

        def report_time(value)
          return clock.call.to_time.utc if value.nil?

          Time.iso8601(value.to_s).utc
        rescue ArgumentError
          raise Domain::Errors::RuleViolation.new("invalid_request", "Report end time is invalid")
        end

        def command(operation, authorization)
          authorize!(authorization, operation)
          data, replayed = yield
          Result.new(data: data, replayed: replayed)
        end

        def authorize!(authorization, operation)
          return if Contracts::Authorization.trusted?(authorization, operation: operation)
          raise Domain::Errors::RuleViolation.new("forbidden", "Inventory authorization is required")
        end

        def key(value)
          text = value.to_s
          unless text.length.between?(16, 200) && text.match?(/\A[\x21-\x7E]+\z/)
            raise Domain::Errors::RuleViolation.new("invalid_request", "Idempotency key is invalid")
          end
          text
        end
      end
    end
  end
end
