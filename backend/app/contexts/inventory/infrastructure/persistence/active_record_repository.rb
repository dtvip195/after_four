require "bigdecimal"
require "base64"
require "digest"
require "json"

module Inventory
  module Infrastructure
    module Persistence
      class ActiveRecordRepository < Application::Ports::Repository
        Material = MaterialRecord
        Supplier = SupplierRecord
        Recipe = RecipeVersionRecord
        RecipeComponent = RecipeComponentRecord
        Position = PositionRecord
        Movement = MovementRecord
        Receipt = GoodsReceiptRecord
        ReceiptLine = GoodsReceiptLineRecord
        Stocktake = StocktakeRecord
        StocktakeLine = StocktakeLineRecord
        Consumption = ConsumptionRecord
        ConsumptionLine = ConsumptionLineRecord
        Waste = WasteEventRecord
        Audit = AuditEventRecord

        def dashboard(
          organization_id:, branch_id:, from:, to:, movement_cursor: nil, movement_limit: nil
        )
          scope = { organization_id: organization_id, branch_id: branch_id }
          materials = Material.where(scope).order(:code).map { |record| material_snapshot(record) }
          positions = Position.where(scope).includes(:material).order("inventory_materials.code").references(:material)
            .map { |record| position_snapshot(record) }
          recipes = Recipe.where(scope).includes(:components).order(:catalog_variant_id, :version_number)
            .map { |record| recipe_snapshot(record) }
          movement_page = movement_page(
            scope, from: from, to: to, cursor: movement_cursor, limit: movement_limit
          )
          receipts = Receipt.where(scope).includes(:lines).order(received_at: :desc).limit(100)
            .map { |record| receipt_snapshot(record) }
          stocktakes = Stocktake.where(scope).includes(:lines).order(counted_at: :desc).limit(100)
            .map { |record| stocktake_snapshot(record) }
          waste = Waste.where(scope).order(occurred_at: :desc).limit(100)
            .map { |record| waste_snapshot(record) }

          {
            materials: materials,
            suppliers: Supplier.where(scope).order(:code).map { |record| supplier_snapshot(record) },
            recipes: recipes,
            positions: positions,
            movements: movement_page.fetch(:items),
            movement_page: movement_page.except(:items),
            receipts: receipts,
            stocktakes: stocktakes,
            waste_events: waste,
            source_truth: {
              recipe_candidates_imported: false,
              actual_opening_stock_present: stocktakes.any? { |item| item.fetch(:status) == "posted" },
              valuation_method: "moving_weighted_average",
              management_only: true
            }
          }.freeze
        end

        def cost_report(organization_id:, branch_id:, from:, to:)
          cost_visibility({ organization_id: organization_id, branch_id: branch_id }, from, to)
        end

        def consumption_sales_facts(organization_id:, branch_id:, from:, to:)
          scope = Consumption.where(
            organization_id: organization_id,
            branch_id: branch_id,
            status: "posted"
          )
          scope = scope.where("recognized_at >= ?", parse_time(from)) if from.present?
          scope = scope.where("recognized_at < ?", parse_time(to)) if to.present?
          scope.order(:recognized_at, :id).map do |record|
            {
              source_order_id: record.source_order_id.to_s,
              source_order_item_id: record.source_order_item_id.to_s,
              catalog_variant_id: record.catalog_variant_id.to_s,
              sold_quantity: record.sold_quantity,
              recognized_at: record.recognized_at.to_time.utc
            }.freeze
          end
        end

        def create_material(
          organization_id:, branch_id:, actor_id:, id:, attributes:, idempotency_key:, now:
        )
          input = canonical_hash(attributes)
          fingerprint = fingerprint("material.create", input)
          ApplicationRecord.transaction do
            replay = replay("material_created", branch_id, idempotency_key, fingerprint)
            return [ replay, true ] if replay

            base_unit = Domain::Measurement.fetch_unit(input.fetch("base_unit")).base_unit
            unless base_unit == input.fetch("base_unit").to_s
              raise Domain::Errors::RuleViolation.new("invalid_base_unit", "Material base unit must be canonical")
            end
            factor = positive_decimal(input.fetch("purchase_to_base_factor"), "Purchase conversion factor")
            record = Material.create!(
              id: id,
              organization_id: organization_id,
              branch_id: branch_id,
              code: code(input.fetch("code")),
              name: text(input.fetch("name"), 160, "Material name"),
              material_kind: enum(input.fetch("material_kind"), %w[ingredient buy_finished packaging], "Material kind"),
              category: text(input.fetch("category"), 80, "Material category"),
              base_unit: base_unit,
              purchase_unit: text(input.fetch("purchase_unit"), 64, "Purchase unit"),
              purchase_to_base_factor: factor,
              catalog_variant_id: optional_uuid(input["catalog_variant_id"]),
              active: input.fetch("active", true),
              perishable: input.fetch("perishable", false),
              lot_tracking_required: input.fetch("lot_tracking_required", false),
              shelf_life_days: optional_positive_integer(input["shelf_life_days"]),
              storage_notes: optional_text(input["storage_notes"], 500),
              provenance_classification: enum(
                input.fetch("provenance_classification"),
                %w[owner_verified operator_verified supplier_document pending_verification],
                "Material provenance"
              ),
              provenance_reference: text(input.fetch("provenance_reference"), 200, "Material provenance reference"),
              created_by_actor_id: actor_id,
              created_at: now,
              updated_at: now
            )
            if record.material_kind != "buy_finished" && record.catalog_variant_id
              raise Domain::Errors::RuleViolation.new(
                "invalid_material_variant", "Only BUY finished material may reference a Catalog Variant"
              )
            end
            Position.create!(
              id: SecureRandom.uuid,
              organization_id: organization_id,
              branch_id: branch_id,
              inventory_material_id: record.id,
              base_unit: record.base_unit,
              quantity: 0,
              average_unit_cost_vnd: nil,
              initialized: false,
              movement_sequence: 0,
              lock_version: 0,
              created_at: now,
              updated_at: now
            )
            result = material_snapshot(record)
            audit!(scope: record, event_type: "material_created", subject_type: "material",
              subject_id: record.id, actor_id: actor_id, idempotency_key: idempotency_key,
              fingerprint: fingerprint, result: result, now: now)
            [ result, false ]
          end
        rescue ActiveRecord::RecordNotUnique
          raise Application::Ports::Repository::Conflict, "Material identity already exists"
        rescue KeyError, ActiveRecord::RecordInvalid => error
          raise invalid(error)
        end

        def create_supplier(
          organization_id:, branch_id:, actor_id:, id:, attributes:, idempotency_key:, now:
        )
          input = canonical_hash(attributes)
          fingerprint = fingerprint("supplier.create", input)
          ApplicationRecord.transaction do
            replay = replay("supplier_created", branch_id, idempotency_key, fingerprint)
            return [ replay, true ] if replay

            record = Supplier.create!(
              id: id,
              organization_id: organization_id,
              branch_id: branch_id,
              code: code(input.fetch("code")),
              name: text(input.fetch("name"), 160, "Supplier name"),
              document_reference: optional_text(input["document_reference"], 200),
              provenance_classification: enum(
                input.fetch("provenance_classification"),
                %w[owner_verified operator_verified supplier_document pending_verification],
                "Supplier provenance"
              ),
              active: input.fetch("active", true),
              created_by_actor_id: actor_id,
              created_at: now,
              updated_at: now
            )
            result = supplier_snapshot(record)
            audit!(scope: record, event_type: "supplier_created", subject_type: "supplier",
              subject_id: record.id, actor_id: actor_id, idempotency_key: idempotency_key,
              fingerprint: fingerprint, result: result, now: now)
            [ result, false ]
          end
        rescue ActiveRecord::RecordNotUnique
          raise Application::Ports::Repository::Conflict, "Supplier identity already exists"
        rescue KeyError, ActiveRecord::RecordInvalid => error
          raise invalid(error)
        end

        def create_recipe(
          organization_id:, branch_id:, actor_id:, id:, component_ids:, attributes:,
          idempotency_key:, now:
        )
          input = canonical_hash(attributes)
          fingerprint = fingerprint("recipe.create", input)
          ApplicationRecord.transaction do
            replay = replay("recipe_created", branch_id, idempotency_key, fingerprint)
            return [ replay, true ] if replay

            component_input = input.fetch("components")
            material_ids = component_input.map { |item| uuid(item.fetch("material_id")) }
            materials = Material.lock.where(
              organization_id: organization_id, branch_id: branch_id, id: material_ids
            ).index_by { |record| record.id.to_s }
            if materials.length != material_ids.uniq.length
              raise Application::Ports::Repository::NotFound, "Recipe material is outside the Branch"
            end
            variant_id = uuid(input.fetch("catalog_variant_id"))
            version_number = Recipe.where(branch_id: branch_id, catalog_variant_id: variant_id)
              .maximum(:version_number).to_i + 1
            domain = Domain::RecipeVersion.draft(
              id: id,
              organization_id: organization_id,
              branch_id: branch_id,
              catalog_variant_id: variant_id,
              version_number: version_number,
              yield_quantity: input.fetch("yield_quantity"),
              yield_unit: input.fetch("yield_unit"),
              servings_yield: input.fetch("servings_yield"),
              components: component_input.map do |item|
                {
                  material_id: item.fetch("material_id"),
                  quantity: item.fetch("quantity"),
                  unit: item.fetch("unit")
                }
              end,
              evidence_reference: input.fetch("evidence_reference"),
              created_by_actor_id: actor_id,
              created_at: now
            )
            domain.components.each do |component|
              unless materials.fetch(component.material_id).base_unit == component.base_unit
                raise Domain::Errors::RuleViolation.new(
                  "incompatible_unit", "Recipe component unit is incompatible with material"
                )
              end
            end
            record = Recipe.create!(
              id: domain.id,
              organization_id: organization_id,
              branch_id: branch_id,
              catalog_variant_id: domain.catalog_variant_id,
              version_number: domain.version_number,
              status: domain.status,
              yield_quantity: domain.yield_quantity,
              yield_unit: domain.yield_unit,
              servings_yield: domain.servings_yield,
              evidence_reference: domain.evidence_reference,
              created_by_actor_id: actor_id,
              lock_version: 0,
              created_at: now,
              updated_at: now
            )
            domain.components.each do |component|
              RecipeComponent.create!(
                id: component_ids.call,
                inventory_recipe_version_id: record.id,
                inventory_material_id: component.material_id,
                quantity: component.quantity,
                unit: component.unit,
                base_quantity: component.base_quantity,
                base_unit: component.base_unit,
                created_at: now
              )
            end
            record.reload
            result = recipe_snapshot(record)
            audit!(scope: record, event_type: "recipe_created", subject_type: "recipe_version",
              subject_id: record.id, actor_id: actor_id, idempotency_key: idempotency_key,
              fingerprint: fingerprint, result: result, now: now)
            [ result, false ]
          end
        rescue ActiveRecord::RecordNotUnique
          raise Application::Ports::Repository::Conflict, "Recipe identity already exists"
        rescue KeyError, ActiveRecord::RecordInvalid => error
          raise invalid(error)
        end

        def transition_recipe(
          organization_id:, branch_id:, actor_id:, recipe_id:, transition:, expected_version:,
          effective_at:, idempotency_key:, now:
        )
          input = {
            recipe_id: recipe_id.to_s,
            transition: transition.to_s,
            expected_version: expected_version,
            effective_at: effective_at&.to_s
          }
          event_type = {
            submit: "recipe_submitted",
            approve: "recipe_approved",
            activate: "recipe_activated"
          }.fetch(transition) do
            raise Domain::Errors::RuleViolation.new(
              "invalid_request", "Recipe transition is invalid"
            )
          end
          fingerprint = fingerprint("recipe.#{transition}", input)
          ApplicationRecord.transaction do
            replay = replay(event_type, branch_id, idempotency_key, fingerprint)
            return [ replay, true ] if replay

            record = Recipe.includes(:components).lock.find_by(
              id: uuid(recipe_id), organization_id: organization_id, branch_id: branch_id
            ) || raise(Application::Ports::Repository::NotFound)
            domain = recipe_domain(record)
            case transition
            when :submit
              domain.submit(actor_id: actor_id, expected_version: expected_version, now: now)
            when :approve
              domain.approve(actor_id: actor_id, expected_version: expected_version, now: now)
            when :activate
              activation_time = parse_time(effective_at)
              domain.activate(expected_version: expected_version, effective_at: activation_time, now: now)
              current = Recipe.lock.where(
                organization_id: organization_id,
                branch_id: branch_id,
                catalog_variant_id: record.catalog_variant_id,
                status: "effective"
              ).where.not(id: record.id).first
              if current
                unless current.effective_at < activation_time
                  raise Domain::Errors::RuleViolation.new(
                    "recipe_effective_period_conflict",
                    "Recipe effective time must follow the current effective version"
                  )
                end
                current.update!(status: "superseded", superseded_at: activation_time,
                  updated_at: now)
              end
            else
              raise Domain::Errors::RuleViolation.new("invalid_request", "Recipe transition is invalid")
            end
            apply_recipe_domain(record, domain, actor_id, now)
            result = recipe_snapshot(record.reload)
            audit!(scope: record, event_type: event_type, subject_type: "recipe_version",
              subject_id: record.id, actor_id: actor_id, idempotency_key: idempotency_key,
              fingerprint: fingerprint, result: result, now: now)
            [ result, false ]
          end
        rescue ActiveRecord::StaleObjectError
          current = Recipe.find_by(id: recipe_id)
          raise Application::Ports::Repository::Stale.new(current&.lock_version)
        rescue ActiveRecord::RecordNotUnique
          raise Application::Ports::Repository::Conflict, "Another effective Recipe already exists"
        end

        def receive_goods(
          organization_id:, branch_id:, actor_id:, receipt_id:, line_ids:, movement_ids:,
          attributes:, idempotency_key:, now:
        )
          input = canonical_hash(attributes)
          fingerprint = fingerprint("receipt.post", input)
          ApplicationRecord.transaction do
            replay = replay("goods_received", branch_id, idempotency_key, fingerprint)
            return [ replay, true ] if replay

            supplier = Supplier.lock.find_by(
              id: uuid(input.fetch("supplier_id")), organization_id: organization_id,
              branch_id: branch_id, active: true
            ) || raise(Application::Ports::Repository::NotFound)
            lines = input.fetch("lines")
            unless lines.is_a?(Array) && lines.any?
              raise Domain::Errors::RuleViolation.new("invalid_request", "Goods receipt requires lines")
            end
            material_ids = lines.map { |line| uuid(line.fetch("material_id")) }.uniq.sort
            materials = Material.lock.where(
              id: material_ids, organization_id: organization_id, branch_id: branch_id, active: true
            ).index_by { |record| record.id.to_s }
            raise Application::Ports::Repository::NotFound unless materials.length == material_ids.length

            receipt = Receipt.create!(
              id: receipt_id,
              organization_id: organization_id,
              branch_id: branch_id,
              inventory_supplier_id: supplier.id,
              supplier_document_reference: optional_text(input["supplier_document_reference"], 200),
              status: "posted",
              received_by_actor_id: actor_id,
              idempotency_key: idempotency_key,
              received_at: parse_time(input.fetch("received_at", now)),
              posted_at: now,
              created_at: now,
              updated_at: now
            )
            lines.sort_by { |line| line.fetch("material_id").to_s }.each do |line|
              post_receipt_line!(
                receipt: receipt,
                material: materials.fetch(uuid(line.fetch("material_id"))),
                line: line,
                line_id: line_ids.call,
                movement_id: movement_ids.call,
                actor_id: actor_id,
                key: idempotency_key,
                now: now
              )
            end
            result = receipt_snapshot(receipt.reload)
            audit!(scope: receipt, event_type: "goods_received", subject_type: "goods_receipt",
              subject_id: receipt.id, actor_id: actor_id, idempotency_key: idempotency_key,
              fingerprint: fingerprint, result: result, now: now)
            [ result, false ]
          end
        rescue KeyError, ActiveRecord::RecordInvalid => error
          raise invalid(error)
        end

        def create_stocktake(
          organization_id:, branch_id:, actor_id:, stocktake_id:, line_ids:, attributes:,
          idempotency_key:, now:
        )
          input = canonical_hash(attributes)
          fingerprint = fingerprint("stocktake.count", input)
          ApplicationRecord.transaction do
            replay = replay("stocktake_counted", branch_id, idempotency_key, fingerprint)
            return [ replay, true ] if replay

            lines = input.fetch("lines")
            unless lines.is_a?(Array) && lines.any?
              raise Domain::Errors::RuleViolation.new("invalid_request", "Stocktake requires count lines")
            end
            material_ids = lines.map { |line| uuid(line.fetch("material_id")) }.uniq.sort
            materials = Material.where(
              id: material_ids, organization_id: organization_id, branch_id: branch_id, active: true
            ).index_by { |record| record.id.to_s }
            raise Application::Ports::Repository::NotFound unless materials.length == material_ids.length
            positions = Position.where(branch_id: branch_id, inventory_material_id: material_ids)
              .index_by { |record| record.inventory_material_id.to_s }
            stocktake = Stocktake.create!(
              id: stocktake_id,
              organization_id: organization_id,
              branch_id: branch_id,
              status: "counted",
              cutoff_at: now,
              counted_by_actor_id: actor_id,
              create_idempotency_key: idempotency_key,
              counted_at: now,
              lock_version: 0,
              created_at: now,
              updated_at: now
            )
            lines.each do |line|
              material = materials.fetch(uuid(line.fetch("material_id")))
              position = positions.fetch(material.id.to_s)
              physical = nonnegative_decimal(line.fetch("physical_quantity"), "Physical count")
              cost = optional_nonnegative_decimal(line["verified_unit_cost_vnd"], "Verified unit cost")
              book = position.initialized ? position.quantity : nil
              StocktakeLine.create!(
                id: line_ids.call,
                inventory_stocktake_id: stocktake.id,
                inventory_material_id: material.id,
                book_quantity: book,
                book_movement_sequence: position.movement_sequence,
                physical_quantity: physical,
                variance_quantity: book && physical - book,
                base_unit: material.base_unit,
                verified_unit_cost_vnd: cost,
                created_at: now
              )
            end
            result = stocktake_snapshot(stocktake.reload)
            audit!(scope: stocktake, event_type: "stocktake_counted", subject_type: "stocktake",
              subject_id: stocktake.id, actor_id: actor_id, idempotency_key: idempotency_key,
              fingerprint: fingerprint, result: result, now: now)
            [ result, false ]
          end
        rescue KeyError, ActiveRecord::RecordInvalid => error
          raise invalid(error)
        end

        def post_stocktake(
          organization_id:, branch_id:, actor_id:, stocktake_id:, reason:, expected_version:,
          movement_ids:, idempotency_key:, now:
        )
          input = { stocktake_id: stocktake_id.to_s, reason: reason.to_s,
                    expected_version: expected_version }
          fingerprint = fingerprint("stocktake.post", input)
          ApplicationRecord.transaction do
            replay = replay("stocktake_posted", branch_id, idempotency_key, fingerprint)
            return [ replay, true ] if replay

            stocktake = Stocktake.includes(:lines).lock.find_by(
              id: uuid(stocktake_id), organization_id: organization_id, branch_id: branch_id
            ) || raise(Application::Ports::Repository::NotFound)
            unless stocktake.status == "counted"
              raise Domain::Errors::RuleViolation.new("invalid_state_transition", "Stocktake is already posted")
            end
            unless stocktake.lock_version == Integer(expected_version)
              raise Application::Ports::Repository::Stale.new(stocktake.lock_version)
            end
            normalized_reason = text(reason, 500, "Stocktake posting reason")
            stocktake.lines.sort_by(&:inventory_material_id).each do |line|
              position = Position.lock.find_by!(
                branch_id: branch_id, inventory_material_id: line.inventory_material_id
              )
              domain = position_domain(position)
              was_initialized = domain.initialized?
              movement = if line.book_quantity.nil?
                unless !domain.initialized? &&
                    position.movement_sequence == line.book_movement_sequence
                  raise Domain::Errors::RuleViolation.new(
                    "stocktake_concurrent_initialization",
                    "Stock was initialized after this opening count; recount is required"
                  )
                end
                domain.reconcile(
                  physical_quantity: line.physical_quantity.to_s("F"),
                  unit_cost_vnd: line.verified_unit_cost_vnd&.to_s("F")
                )
              else
                domain.adjust(
                  quantity_delta: line.variance_quantity.to_s("F"),
                  unit_cost_vnd: line.verified_unit_cost_vnd&.to_s("F")
                )
              end
              if movement.quantity.zero?
                persist_position!(position, domain, position.movement_sequence, now)
                next
              end

              sequence = position.movement_sequence + 1
              create_movement!(
                id: movement_ids.call,
                position: position,
                sequence: sequence,
                movement_type: was_initialized ? "stocktake_adjustment" : "opening_count",
                quantity_delta: movement.quantity,
                unit_cost: movement.unit_cost_vnd,
                total_cost: movement.total_cost_vnd,
                source_type: "stocktake",
                source_id: stocktake.id,
                actor_id: actor_id,
                reason: normalized_reason,
                idempotency_key: derived_key(idempotency_key, line.inventory_material_id),
                now: now,
                balance_after: domain.quantity
              )
              persist_position!(position, domain, sequence, now)
            end
            stocktake.update!(
              status: "posted",
              approved_by_actor_id: actor_id,
              reason: normalized_reason,
              post_idempotency_key: idempotency_key,
              posted_at: now,
              updated_at: now
            )
            result = stocktake_snapshot(stocktake.reload)
            audit!(scope: stocktake, event_type: "stocktake_posted", subject_type: "stocktake",
              subject_id: stocktake.id, actor_id: actor_id, idempotency_key: idempotency_key,
              fingerprint: fingerprint, result: result, now: now)
            [ result, false ]
          end
        rescue ActiveRecord::RecordNotFound
          raise Application::Ports::Repository::NotFound
        end

        def record_waste(
          organization_id:, branch_id:, actor_id:, waste_id:, movement_id:, attributes:,
          idempotency_key:, now:
        )
          input = canonical_hash(attributes)
          fingerprint = fingerprint("waste.record", input)
          ApplicationRecord.transaction do
            replay = replay("waste_recorded", branch_id, idempotency_key, fingerprint)
            return [ replay, true ] if replay

            material = Material.find_by(
              id: uuid(input.fetch("material_id")), organization_id: organization_id,
              branch_id: branch_id, active: true
            ) || raise(Application::Ports::Repository::NotFound)
            measurement = Domain::Measurement.new(
              quantity: input.fetch("quantity"), unit: input.fetch("unit")
            )
            unless measurement.base_unit == material.base_unit
              raise Domain::Errors::RuleViolation.new("incompatible_unit", "Waste unit is incompatible")
            end
            position = Position.lock.find_by!(branch_id: branch_id, inventory_material_id: material.id)
            domain = position_domain(position)
            movement = domain.consume(quantity: measurement.base_quantity)
            sequence = position.movement_sequence + 1
            create_movement!(
              id: movement_id,
              position: position,
              sequence: sequence,
              movement_type: "waste",
              quantity_delta: movement.quantity,
              unit_cost: movement.unit_cost_vnd,
              total_cost: movement.total_cost_vnd,
              source_type: "waste_event",
              source_id: waste_id,
              actor_id: actor_id,
              reason: text(input.fetch("explanation"), 500, "Waste explanation"),
              idempotency_key: derived_key(idempotency_key, material.id),
              now: now,
              balance_after: domain.quantity
            )
            persist_position!(position, domain, sequence, now)
            waste = Waste.create!(
              id: waste_id,
              organization_id: organization_id,
              branch_id: branch_id,
              inventory_material_id: material.id,
              reason_code: enum(input.fetch("reason_code"),
                %w[expired_spoiled preparation_error dropped_damaged remake stocktake_discrepancy other],
                "Waste reason"),
              explanation: text(input.fetch("explanation"), 500, "Waste explanation"),
              quantity: measurement.base_quantity,
              base_unit: measurement.base_unit,
              related_preparation_item_id: optional_uuid(input["related_preparation_item_id"]),
              related_stocktake_id: optional_uuid(input["related_stocktake_id"]),
              recorded_by_actor_id: actor_id,
              movement_id: movement_id,
              idempotency_key: idempotency_key,
              occurred_at: parse_time(input.fetch("occurred_at", now)),
              created_at: now
            )
            result = waste_snapshot(waste)
            audit!(scope: waste, event_type: "waste_recorded", subject_type: "waste_event",
              subject_id: waste.id, actor_id: actor_id, idempotency_key: idempotency_key,
              fingerprint: fingerprint, result: result, now: now)
            [ result, false ]
          end
        rescue ActiveRecord::RecordNotFound
          raise Application::Ports::Repository::NotFound
        rescue KeyError, ActiveRecord::RecordInvalid => error
          raise invalid(error)
        end

        def consume_preparation_item(
          organization_id:, branch_id:, actor_id:, ticket_id:, item_id:, order_id:,
          source_order_item_id:, catalog_variant_id:, sold_quantity:, idempotency_key:,
          recognized_at:, consumption_id:, movement_ids:, line_ids:
        )
          ApplicationRecord.transaction do
            existing = Consumption.find_by(branch_id: branch_id, preparation_item_id: item_id)
            return { status: existing.status, replayed: true } if existing

            recipe = Recipe.includes(:components).where(
              organization_id: organization_id,
              branch_id: branch_id,
              catalog_variant_id: catalog_variant_id,
              status: %w[effective superseded]
            ).where(
              "effective_at <= :recognized_at AND " \
                "(superseded_at IS NULL OR superseded_at > :recognized_at)",
              recognized_at: recognized_at
            ).order(effective_at: :desc).first
            return { status: "manual_control_no_effective_recipe", replayed: false } unless recipe

            requirements = recipe.components.map do |component|
              [ component, component.base_quantity * Integer(sold_quantity) / recipe.servings_yield ]
            end
            positions = Position.lock.where(
              branch_id: branch_id,
              inventory_material_id: requirements.map { |component, _| component.inventory_material_id }.sort
            ).index_by { |record| record.inventory_material_id.to_s }
            domains = requirements.to_h do |component, quantity|
              position = positions.fetch(component.inventory_material_id.to_s) do
                raise Application::Ports::Repository::NotFound
              end
              domain = position_domain(position)
              movement = domain.consume(quantity: quantity)
              [ component.inventory_material_id.to_s, [ position, domain, movement ] ]
            end
            consumption = Consumption.create!(
              id: consumption_id,
              organization_id: organization_id,
              branch_id: branch_id,
              preparation_ticket_id: ticket_id,
              preparation_item_id: item_id,
              source_order_id: order_id,
              source_order_item_id: source_order_item_id,
              catalog_variant_id: catalog_variant_id,
              sold_quantity: sold_quantity,
              inventory_recipe_version_id: recipe.id,
              actor_id: actor_id,
              idempotency_key: idempotency_key,
              status: "posted",
              recognized_at: recognized_at
            )
            requirements.each do |component, quantity|
              position, domain, movement = domains.fetch(component.inventory_material_id.to_s)
              sequence = position.movement_sequence + 1
              movement_id = movement_ids.call
              create_movement!(
                id: movement_id,
                position: position,
                sequence: sequence,
                movement_type: "consumption",
                quantity_delta: movement.quantity,
                unit_cost: movement.unit_cost_vnd,
                total_cost: movement.total_cost_vnd,
                source_type: "preparation_consumption",
                source_id: consumption.id,
                actor_id: actor_id,
                reason: nil,
                idempotency_key: derived_key(idempotency_key, component.inventory_material_id),
                now: recognized_at,
                balance_after: domain.quantity
              )
              persist_position!(position, domain, sequence, recognized_at)
              ConsumptionLine.create!(
                id: line_ids.call,
                inventory_consumption_id: consumption.id,
                inventory_material_id: component.inventory_material_id,
                quantity: quantity,
                base_unit: component.base_unit,
                unit_cost_vnd: movement.unit_cost_vnd,
                total_cost_vnd: movement.total_cost_vnd,
                movement_id: movement_id,
                created_at: recognized_at
              )
            end
            audit!(scope: consumption, event_type: "consumption_posted",
              subject_type: "consumption", subject_id: consumption.id, actor_id: actor_id,
              idempotency_key: idempotency_key,
              fingerprint: fingerprint("consumption.post", {
                item_id: item_id, recipe_id: recipe.id, quantity: sold_quantity
              }), result: { id: consumption.id, status: consumption.status }, now: recognized_at)
            { status: "posted", replayed: false, recipe_version_id: recipe.id }
          end
        rescue KeyError, ActiveRecord::RecordInvalid => error
          raise invalid(error)
        end

        private

        def post_receipt_line!(receipt:, material:, line:, line_id:, movement_id:, actor_id:, key:, now:)
          received = positive_decimal(line.fetch("received_quantity"), "Received quantity")
          accepted = nonnegative_decimal(line.fetch("accepted_quantity"), "Accepted quantity")
          rejected = nonnegative_decimal(line.fetch("rejected_quantity", "0"), "Rejected quantity")
          unless received == accepted + rejected
            raise Domain::Errors::RuleViolation.new(
              "invalid_receipt_quantity", "Received quantity must equal accepted plus rejected"
            )
          end
          unit = text(line.fetch("purchase_unit"), 64, "Purchase unit")
          normalized = if accepted.zero? && unit == material.purchase_unit
            BigDecimal("0")
          elsif accepted.zero? && Domain::Measurement::UNITS.key?(unit.downcase)
            definition = Domain::Measurement.fetch_unit(unit.downcase)
            unless definition.base_unit == material.base_unit
              raise Domain::Errors::RuleViolation.new("incompatible_unit", "Receipt unit is incompatible")
            end
            BigDecimal("0")
          elsif unit == material.purchase_unit
            accepted * material.purchase_to_base_factor
          elsif Domain::Measurement::UNITS.key?(unit.downcase)
            measurement = Domain::Measurement.new(quantity: accepted, unit: unit.downcase)
            unless measurement.base_unit == material.base_unit
              raise Domain::Errors::RuleViolation.new("incompatible_unit", "Receipt unit is incompatible")
            end
            measurement.base_quantity
          else
            raise Domain::Errors::RuleViolation.new(
              "invalid_conversion_factor", "Receipt purchase unit has no approved conversion"
            )
          end
          classification = enum(line.fetch("cost_evidence_classification"),
            %w[verified_actual missing], "Receipt cost evidence")
          total_cost = optional_nonnegative_decimal(line["actual_total_cost_vnd"], "Actual total cost")
          reference = optional_text(line["cost_evidence_reference"], 200)
          if classification == "verified_actual" && (total_cost.nil? || reference.nil?)
            raise Domain::Errors::RuleViolation.new(
              "cost_evidence_missing", "Verified cost requires amount and evidence"
            )
          end
          if classification == "missing" && total_cost
            raise Domain::Errors::RuleViolation.new(
              "cost_evidence_invalid", "Missing cost cannot include an amount"
            )
          end
          if accepted.zero? && (classification != "missing" || total_cost)
            raise Domain::Errors::RuleViolation.new(
              "cost_evidence_invalid", "Fully rejected quantity cannot include accepted-goods cost"
            )
          end
          posted_movement_id = nil
          if normalized.positive?
            unit_cost = total_cost && total_cost / normalized
            position = Position.lock.find_by!(
              branch_id: receipt.branch_id, inventory_material_id: material.id
            )
            domain = position_domain(position)
            movement = domain.receive(quantity: normalized, unit_cost_vnd: unit_cost)
            sequence = position.movement_sequence + 1
            create_movement!(
              id: movement_id,
              position: position,
              sequence: sequence,
              movement_type: "receipt",
              quantity_delta: movement.quantity,
              unit_cost: movement.unit_cost_vnd,
              total_cost: movement.total_cost_vnd,
              source_type: "goods_receipt",
              source_id: receipt.id,
              actor_id: actor_id,
              reason: optional_text(line["condition_note"], 500),
              idempotency_key: derived_key(key, material.id),
              now: now,
              balance_after: domain.quantity
            )
            persist_position!(position, domain, sequence, now)
            posted_movement_id = movement_id
          end
          ReceiptLine.create!(
            id: line_id,
            inventory_goods_receipt_id: receipt.id,
            inventory_material_id: material.id,
            received_quantity: received,
            accepted_quantity: accepted,
            rejected_quantity: rejected,
            purchase_unit: unit,
            normalized_base_quantity: normalized,
            base_unit: material.base_unit,
            actual_total_cost_vnd: total_cost,
            cost_evidence_classification: classification,
            cost_evidence_reference: reference,
            lot_reference: optional_text(line["lot_reference"], 120),
            expires_on: optional_date(line["expires_on"]),
            condition_note: optional_text(line["condition_note"], 500),
            movement_id: posted_movement_id,
            created_at: now
          )
        end

        def create_movement!(
          id:, position:, sequence:, movement_type:, quantity_delta:, unit_cost:, total_cost:,
          source_type:, source_id:, actor_id:, reason:, idempotency_key:, now:, balance_after:
        )
          Movement.create!(
            id: id,
            organization_id: position.organization_id,
            branch_id: position.branch_id,
            inventory_material_id: position.inventory_material_id,
            sequence_number: sequence,
            movement_type: movement_type,
            quantity_delta: quantity_delta,
            base_unit: position.base_unit,
            balance_after: balance_after,
            unit_cost_vnd: unit_cost,
            total_cost_vnd: total_cost,
            valuation_status: unit_cost.nil? ? "unvalued" : "valued",
            source_type: source_type,
            source_id: source_id,
            actor_id: actor_id,
            reason: reason,
            idempotency_key: idempotency_key,
            effective_at: now,
            recorded_at: now
          )
        end

        def persist_position!(record, domain, sequence, now)
          record.update!(
            quantity: domain.quantity,
            average_unit_cost_vnd: domain.average_unit_cost_vnd,
            initialized: domain.initialized?,
            movement_sequence: sequence,
            updated_at: now
          )
        end

        def position_domain(record)
          Domain::StockPosition.new(
            material_id: record.inventory_material_id,
            base_unit: record.base_unit,
            quantity: record.quantity.to_s("F"),
            average_unit_cost_vnd: record.average_unit_cost_vnd&.to_s("F"),
            initialized: record.initialized,
            lock_version: record.lock_version
          )
        end

        def recipe_domain(record)
          Domain::RecipeVersion.new(
            id: record.id,
            organization_id: record.organization_id,
            branch_id: record.branch_id,
            catalog_variant_id: record.catalog_variant_id,
            version_number: record.version_number,
            yield_quantity: record.yield_quantity.to_s("F"),
            yield_unit: record.yield_unit,
            servings_yield: record.servings_yield.to_s("F"),
            components: record.components.map do |component|
              {
                material_id: component.inventory_material_id,
                quantity: component.quantity.to_s("F"),
                unit: component.unit
              }
            end,
            evidence_reference: record.evidence_reference,
            created_by_actor_id: record.created_by_actor_id,
            created_at: record.created_at.to_time,
            status: record.status,
            submitted_by_actor_id: record.submitted_by_actor_id,
            approved_by_actor_id: record.approved_by_actor_id,
            effective_at: record.effective_at&.to_time,
            superseded_at: record.superseded_at&.to_time,
            lock_version: record.lock_version,
            updated_at: record.updated_at.to_time
          )
        end

        def apply_recipe_domain(record, domain, actor_id, now)
          attributes = {
            status: domain.status,
            updated_at: now
          }
          case domain.status
          when "submitted"
            attributes.merge!(submitted_by_actor_id: actor_id, submitted_at: now)
          when "approved"
            attributes.merge!(approved_by_actor_id: actor_id, approved_at: now)
          when "effective"
            attributes.merge!(effective_at: domain.effective_at)
          end
          record.update!(attributes)
        end

        def cost_visibility(scope, from, to)
          positions = Position.where(scope).to_a
          valued_positions = positions.select { |position| position.initialized && position.quantity.positive? }
          missing = positions.any? { |position| !position.initialized } ||
            valued_positions.any? { |position| position.average_unit_cost_vnd.nil? }
          inventory_value = unless missing
            valued_positions.sum(BigDecimal("0")) do |position|
              position.quantity * position.average_unit_cost_vnd
            end
          end
          movement_scope = Movement.where(scope)
          movement_scope = movement_scope.where("effective_at >= ?", parse_time(from)) if from.present?
          movement_scope = movement_scope.where("effective_at < ?", parse_time(to)) if to.present?
          consumption = movement_cost(movement_scope.where(movement_type: "consumption"))
          waste = movement_cost(movement_scope.where(movement_type: "waste"))
          product_consumption_costs = product_consumption_costs(scope, from, to)
          cost_trend = cost_trend(movement_scope)
          recipe_as_of = to.present? ? parse_time(to) : Time.current.utc
          recipe_costs = Recipe.where(scope.merge(status: %w[effective superseded]))
            .where(
              "effective_at <= :recipe_as_of AND " \
                "(superseded_at IS NULL OR superseded_at > :recipe_as_of)",
              recipe_as_of: recipe_as_of
            ).includes(:components).map do |recipe|
            component_positions = Position.where(
              branch_id: scope.fetch(:branch_id),
              inventory_material_id: recipe.components.map(&:inventory_material_id)
            ).index_by { |position| position.inventory_material_id.to_s }
            unavailable = recipe.components.any? do |component|
              position = component_positions[component.inventory_material_id.to_s]
              position.nil? || position.average_unit_cost_vnd.nil?
            end
            cost = unless unavailable
              recipe.components.sum(BigDecimal("0")) do |component|
                position = component_positions.fetch(component.inventory_material_id.to_s)
                component.base_quantity * position.average_unit_cost_vnd / recipe.servings_yield
              end
            end
            {
              recipe_version_id: recipe.id,
              catalog_variant_id: recipe.catalog_variant_id,
              version_number: recipe.version_number,
              standard_cost_per_serving_vnd: decimal_output(cost),
              assurance: cost ? "verified_internal_source" : "missing_input"
            }
          end
          {
            valuation_method: "moving_weighted_average",
            inventory_value_vnd: decimal_output(inventory_value),
            inventory_value_assurance: missing ? "missing_input" : "verified_internal_source",
            actual_consumption_cost_vnd: decimal_output(consumption.fetch(:value)),
            actual_consumption_assurance: consumption.fetch(:assurance),
            waste_cost_vnd: decimal_output(waste.fetch(:value)),
            waste_cost_assurance: waste.fetch(:assurance),
            recipe_standard_costs: recipe_costs,
            product_consumption_costs: product_consumption_costs,
            cost_trend: cost_trend
          }
        end

        def movement_page(scope, from:, to:, cursor:, limit:)
          page_size = limit.nil? ? 50 : Integer(limit)
          unless page_size.between?(1, 200)
            raise Domain::Errors::RuleViolation.new(
              "invalid_request", "Movement page size must be between 1 and 200"
            )
          end
          relation = Movement.where(scope)
          relation = relation.where("effective_at >= ?", parse_time(from)) if from.present?
          relation = relation.where("effective_at < ?", parse_time(to)) if to.present?
          if cursor.present?
            recorded_at, id = decode_movement_cursor(cursor)
            relation = relation.where(
              "recorded_at < :recorded_at OR (recorded_at = :recorded_at AND id < :id)",
              recorded_at: recorded_at,
              id: id
            )
          end
          rows = relation.order(recorded_at: :desc, id: :desc).limit(page_size + 1).to_a
          has_more = rows.length > page_size
          page = rows.first(page_size)
          {
            items: page.map { |record| movement_snapshot(record) },
            limit: page_size,
            next_cursor: has_more ? encode_movement_cursor(page.last) : nil
          }
        rescue ArgumentError, TypeError
          raise Domain::Errors::RuleViolation.new("invalid_request", "Movement cursor is invalid")
        end

        def encode_movement_cursor(record)
          Base64.urlsafe_encode64(
            "#{record.recorded_at.iso8601(6)}|#{record.id}", padding: false
          )
        end

        def decode_movement_cursor(value)
          decoded = Base64.urlsafe_decode64(value.to_s)
          timestamp, id = decoded.split("|", 2)
          [ Time.iso8601(timestamp).utc, uuid(id) ]
        rescue ArgumentError
          raise Domain::Errors::RuleViolation.new("invalid_request", "Movement cursor is invalid")
        end

        def product_consumption_costs(scope, from, to)
          records = Consumption.where(scope.merge(status: "posted")).includes(:lines)
          records = records.where("recognized_at >= ?", parse_time(from)) if from.present?
          records = records.where("recognized_at < ?", parse_time(to)) if to.present?
          records.group_by { |record| record.catalog_variant_id.to_s }.map do |variant_id, items|
            costs = items.flat_map(&:lines).map(&:total_cost_vnd)
            missing = costs.any?(&:nil?)
            {
              catalog_variant_id: variant_id,
              actual_consumption_cost_vnd: decimal_output(
                missing ? nil : costs.sum(BigDecimal("0"))
              ),
              assurance: missing ? "missing_input" : "verified_internal_source",
              consumption_count: items.length
            }
          end.sort_by { |item| item.fetch(:catalog_variant_id) }
        end

        def cost_trend(movement_scope)
          movement_scope.where(movement_type: %w[consumption waste]).order(:effective_at, :id)
            .group_by { |movement| movement.effective_at.to_date.iso8601 }
            .map do |date, movements|
              consumption = movement_cost_from_rows(
                movements.select { |movement| movement.movement_type == "consumption" }
              )
              waste = movement_cost_from_rows(
                movements.select { |movement| movement.movement_type == "waste" }
              )
              {
                date: date,
                actual_consumption_cost_vnd: decimal_output(consumption.fetch(:value)),
                actual_consumption_assurance: consumption.fetch(:assurance),
                waste_cost_vnd: decimal_output(waste.fetch(:value)),
                waste_cost_assurance: waste.fetch(:assurance)
              }
            end
        end

        def movement_cost(scope)
          movement_cost_from_rows(scope.to_a)
        end

        def movement_cost_from_rows(rows)
          return { value: BigDecimal("0"), assurance: "verified_internal_source" } if rows.empty?
          return { value: nil, assurance: "missing_input" } if rows.any? { |row| row.total_cost_vnd.nil? }
          value = rows.sum(BigDecimal("0")) { |row| row.total_cost_vnd }
          { value: value, assurance: "verified_internal_source" }
        end

        def replay(event_type, branch_id, key, expected_fingerprint)
          event = Audit.find_by(branch_id: branch_id, event_type: event_type, idempotency_key: key)
          return unless event
          unless event.metadata.fetch("request_fingerprint") == expected_fingerprint
            raise Domain::Errors::RuleViolation.new(
              "idempotency_conflict", "Idempotency key has different input"
            )
          end
          deep_symbolize(event.metadata.fetch("result"))
        end

        def audit!(
          scope:, event_type:, subject_type:, subject_id:, actor_id:, idempotency_key:,
          fingerprint:, result:, now:
        )
          Audit.create!(
            id: SecureRandom.uuid,
            organization_id: scope.organization_id,
            branch_id: scope.branch_id,
            event_type: event_type,
            subject_type: subject_type,
            subject_id: subject_id,
            actor_id: actor_id,
            idempotency_key: idempotency_key,
            metadata: {
              "request_fingerprint" => fingerprint,
              "result" => JSON.parse(JSON.generate(result))
            },
            occurred_at: now
          )
        end

        def fingerprint(operation, input)
          Digest::SHA256.hexdigest(JSON.generate({ "operation" => operation, "input" => deep_sort(input) }))
        end

        def deep_sort(value)
          case value
          when Hash then value.to_h.transform_keys(&:to_s).sort.to_h.transform_values { |item| deep_sort(item) }
          when Array then value.map { |item| deep_sort(item) }
          else value
          end
        end

        def deep_symbolize(value)
          case value
          when Hash then value.to_h.transform_keys(&:to_sym).transform_values { |item| deep_symbolize(item) }
          when Array then value.map { |item| deep_symbolize(item) }
          else value
          end
        end

        def canonical_hash(value)
          value.to_h.transform_keys(&:to_s).transform_values do |item|
            case item
            when Hash then canonical_hash(item)
            when ActionController::Parameters then canonical_hash(item)
            when Array then item.map { |entry| entry.respond_to?(:to_h) ? canonical_hash(entry) : entry }
            else item
            end
          end
        rescue NoMethodError
          raise Domain::Errors::RuleViolation.new("invalid_request", "Inventory request is invalid")
        end

        def material_snapshot(record)
          {
            id: record.id,
            code: record.code,
            name: record.name,
            material_kind: record.material_kind,
            category: record.category,
            base_unit: record.base_unit,
            purchase_unit: record.purchase_unit,
            purchase_to_base_factor: decimal_output(record.purchase_to_base_factor),
            catalog_variant_id: record.catalog_variant_id,
            active: record.active,
            perishable: record.perishable,
            lot_tracking_required: record.lot_tracking_required,
            shelf_life_days: record.shelf_life_days,
            storage_notes: record.storage_notes,
            provenance_classification: record.provenance_classification,
            provenance_reference: record.provenance_reference,
            version: record.lock_version
          }
        end

        def supplier_snapshot(record)
          {
            id: record.id,
            code: record.code,
            name: record.name,
            document_reference: record.document_reference,
            provenance_classification: record.provenance_classification,
            active: record.active,
            version: record.lock_version
          }
        end

        def recipe_snapshot(record)
          {
            id: record.id,
            catalog_variant_id: record.catalog_variant_id,
            version_number: record.version_number,
            status: record.status,
            yield_quantity: decimal_output(record.yield_quantity),
            yield_unit: record.yield_unit,
            servings_yield: decimal_output(record.servings_yield),
            evidence_reference: record.evidence_reference,
            components: record.components.map do |component|
              {
                id: component.id,
                material_id: component.inventory_material_id,
                quantity: decimal_output(component.quantity),
                unit: component.unit,
                base_quantity: decimal_output(component.base_quantity),
                base_unit: component.base_unit
              }
            end,
            submitted_at: record.submitted_at&.iso8601,
            approved_at: record.approved_at&.iso8601,
            effective_at: record.effective_at&.iso8601,
            superseded_at: record.superseded_at&.iso8601,
            version: record.lock_version
          }
        end

        def position_snapshot(record)
          state = if !record.initialized
            "not_initialized"
          elsif record.quantity.zero?
            "zero"
          elsif record.average_unit_cost_vnd.nil?
            "unvalued"
          else
            "valued"
          end
          {
            id: record.id,
            material_id: record.inventory_material_id,
            material_code: record.material.code,
            material_name: record.material.name,
            quantity: decimal_output(record.quantity),
            base_unit: record.base_unit,
            average_unit_cost_vnd: decimal_output(record.average_unit_cost_vnd),
            state: state,
            movement_sequence: record.movement_sequence,
            version: record.lock_version
          }
        end

        def movement_snapshot(record)
          {
            id: record.id,
            material_id: record.inventory_material_id,
            sequence_number: record.sequence_number,
            movement_type: record.movement_type,
            quantity_delta: decimal_output(record.quantity_delta),
            base_unit: record.base_unit,
            balance_after: decimal_output(record.balance_after),
            unit_cost_vnd: decimal_output(record.unit_cost_vnd),
            total_cost_vnd: decimal_output(record.total_cost_vnd),
            valuation_status: record.valuation_status,
            source_type: record.source_type,
            source_id: record.source_id,
            reason: record.reason,
            effective_at: record.effective_at.iso8601,
            recorded_at: record.recorded_at.iso8601
          }
        end

        def receipt_snapshot(record)
          {
            id: record.id,
            supplier_id: record.inventory_supplier_id,
            supplier_document_reference: record.supplier_document_reference,
            status: record.status,
            received_at: record.received_at.iso8601,
            posted_at: record.posted_at.iso8601,
            lines: record.lines.map do |line|
              {
                id: line.id,
                material_id: line.inventory_material_id,
                received_quantity: decimal_output(line.received_quantity),
                accepted_quantity: decimal_output(line.accepted_quantity),
                rejected_quantity: decimal_output(line.rejected_quantity),
                purchase_unit: line.purchase_unit,
                normalized_base_quantity: decimal_output(line.normalized_base_quantity),
                base_unit: line.base_unit,
                actual_total_cost_vnd: decimal_output(line.actual_total_cost_vnd),
                cost_evidence_classification: line.cost_evidence_classification,
                cost_evidence_reference: line.cost_evidence_reference,
                lot_reference: line.lot_reference,
                expires_on: line.expires_on&.iso8601
              }
            end
          }
        end

        def stocktake_snapshot(record)
          {
            id: record.id,
            status: record.status,
            cutoff_at: record.cutoff_at.iso8601,
            counted_at: record.counted_at.iso8601,
            posted_at: record.posted_at&.iso8601,
            reason: record.reason,
            version: record.lock_version,
            lines: record.lines.map do |line|
              {
                id: line.id,
                material_id: line.inventory_material_id,
                book_quantity: decimal_output(line.book_quantity),
                book_movement_sequence: line.book_movement_sequence,
                physical_quantity: decimal_output(line.physical_quantity),
                variance_quantity: decimal_output(line.variance_quantity),
                base_unit: line.base_unit,
                verified_unit_cost_vnd: decimal_output(line.verified_unit_cost_vnd)
              }
            end
          }
        end

        def waste_snapshot(record)
          {
            id: record.id,
            material_id: record.inventory_material_id,
            reason_code: record.reason_code,
            explanation: record.explanation,
            quantity: decimal_output(record.quantity),
            base_unit: record.base_unit,
            related_preparation_item_id: record.related_preparation_item_id,
            related_stocktake_id: record.related_stocktake_id,
            movement_id: record.movement_id,
            occurred_at: record.occurred_at.iso8601
          }
        end

        def invalid(error)
          Domain::Errors::RuleViolation.new("invalid_request", error.message)
        end

        def code(value)
          normalized = value.to_s.strip.upcase
          unless normalized.match?(/\A[A-Z0-9][A-Z0-9_-]{1,63}\z/)
            raise Domain::Errors::RuleViolation.new("invalid_code", "Code is invalid")
          end
          normalized
        end

        def text(value, maximum, label)
          normalized = value.to_s.strip.gsub(/\s+/, " ")
          if normalized.empty? || normalized.length > maximum
            raise Domain::Errors::RuleViolation.new("invalid_request", "#{label} is invalid")
          end
          normalized
        end

        def optional_text(value, maximum)
          return if value.nil? || value.to_s.strip.empty?
          text(value, maximum, "Text")
        end

        def enum(value, allowed, label)
          normalized = value.to_s
          unless allowed.include?(normalized)
            raise Domain::Errors::RuleViolation.new("invalid_request", "#{label} is invalid")
          end
          normalized
        end

        def uuid(value)
          normalized = value.to_s.downcase
          unless normalized.match?(Domain::RecipeVersion::UUID_PATTERN)
            raise Domain::Errors::RuleViolation.new("invalid_request", "Identity is invalid")
          end
          normalized
        end

        def optional_uuid(value) = value.nil? || value.to_s.empty? ? nil : uuid(value)

        def positive_decimal(value, label)
          number = BigDecimal(value.to_s)
          raise ArgumentError unless number.positive?
          number
        rescue ArgumentError, TypeError
          raise Domain::Errors::RuleViolation.new("invalid_request", "#{label} must be positive")
        end

        def nonnegative_decimal(value, label)
          number = BigDecimal(value.to_s)
          raise ArgumentError if number.negative?
          number
        rescue ArgumentError, TypeError
          raise Domain::Errors::RuleViolation.new("invalid_request", "#{label} cannot be negative")
        end

        def optional_nonnegative_decimal(value, label)
          value.nil? || value.to_s.empty? ? nil : nonnegative_decimal(value, label)
        end

        def optional_positive_integer(value)
          return if value.nil? || value.to_s.empty?
          number = Integer(value)
          raise ArgumentError unless number.positive?
          number
        rescue ArgumentError, TypeError
          raise Domain::Errors::RuleViolation.new("invalid_request", "Value must be a positive integer")
        end

        def parse_time(value)
          return value.to_time.utc if value.respond_to?(:to_time)
          Time.iso8601(value.to_s).utc
        rescue ArgumentError, TypeError
          raise Domain::Errors::RuleViolation.new("invalid_request", "Timestamp is invalid")
        end

        def optional_date(value)
          return if value.nil? || value.to_s.empty?
          Date.iso8601(value.to_s)
        rescue ArgumentError
          raise Domain::Errors::RuleViolation.new("invalid_request", "Date is invalid")
        end

        def derived_key(key, discriminator)
          Digest::SHA256.hexdigest("#{key}:#{discriminator}")
        end

        def decimal_output(value)
          return if value.nil?

          BigDecimal(value.to_s).to_s("F")
        end
      end
    end
  end
end
