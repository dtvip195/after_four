require "digest"
require "json"
require "securerandom"

module Catalog
  module Infrastructure
    module Persistence
      class ActiveRecordCatalogAdministration
        Change = Application::Contracts::CatalogChange
        Scope = Application::Contracts::CatalogScope
        Errors = Application::Errors

        TYPE_RECORDS = {
          category: CategoryRecord,
          variant: ProductVariantRecord,
          modifier_group: ModifierGroupRecord,
          modifier_option: ModifierOptionRecord
        }.freeze
        COLLECTION_LIMITS = {
          categories: 100,
          products: 250,
          variants: 500,
          modifier_groups: 100,
          modifier_options_per_group: 250,
          modifier_applications: 1_000,
          price_versions: 500,
          branch_assortment: 1_000
        }.freeze

        def snapshot(scope:)
          validate_scope!(scope)
          truncated = []
          {
            categories: serialized_collection(
              CategoryRecord.where(brand_id: scope.brand_id).order(:position, :id),
              :categories,
              truncated
            ),
            products: serialized_collection(
              ProductRecord.where(brand_id: scope.brand_id).order(:name, :id),
              :products,
              truncated
            ),
            variants: serialized_collection(
              ProductVariantRecord.where(brand_id: scope.brand_id).order(:product_id, :position, :id),
              :variants,
              truncated
            ),
            modifier_groups: modifier_groups(scope, truncated),
            modifier_applications: serialized_collection(
              ModifierApplicationRecord.where(brand_id: scope.brand_id).order(:position, :id),
              :modifier_applications,
              truncated
            ),
            price_versions: price_versions(scope, truncated),
            branch_assortment: branch_assortment(scope, truncated),
            branch_menu: branch_menu(scope),
            collection_bounds: {
              limits: COLLECTION_LIMITS,
              truncated: truncated.uniq.freeze
            }.freeze
          }.freeze
        end

        def create_category(scope:, attributes:)
          validate_scope!(scope)
          record = CategoryRecord.create!(
            brand_id: scope.brand_id,
            code: canonical_code(attributes.fetch(:code)),
            name: normalized_name(attributes.fetch(:name)),
            position: integer(attributes.fetch(:position, 0)),
            lifecycle_status: "draft"
          )
          created_change(record, "catalog.category", operation(:category_create))
        rescue KeyError, ArgumentError => error
          raise_validation(error)
        rescue ActiveRecord::RecordInvalid => error
          raise_record_validation(error)
        rescue ActiveRecord::RecordNotUnique
          raise Errors::Conflict
        end

        def update_category(scope:, id:, attributes:, expected_version:)
          permitted = {}
          permitted[:name] = normalized_name(attributes[:name]) if attributes.key?(:name)
          permitted[:position] = integer(attributes[:position]) if attributes.key?(:position)
          update_record(
            record: scoped_record(CategoryRecord, scope:, id:),
            expected_version:,
            permitted:,
            target_type: "catalog.category",
            operation: operation(:category_update)
          )
        end

        def create_product(scope:, attributes:)
          validate_scope!(scope)
          category = scoped_record(CategoryRecord, scope:, id: attributes.fetch(:category_id))
          record = ProductRecord.create!(
            brand_id: scope.brand_id,
            category_id: category.id,
            code: canonical_code(attributes.fetch(:code)),
            name: normalized_name(attributes.fetch(:name)),
            description: normalized_optional_text(attributes[:description]),
            lifecycle_status: "draft"
          )
          created_change(record, "catalog.product", operation(:product_create))
        rescue KeyError, ArgumentError => error
          raise_validation(error)
        rescue ActiveRecord::RecordInvalid => error
          raise_record_validation(error)
        rescue ActiveRecord::RecordNotUnique
          raise Errors::Conflict
        end

        def update_product(scope:, id:, attributes:, expected_version:)
          permitted = {}
          permitted[:name] = normalized_name(attributes[:name]) if attributes.key?(:name)
          permitted[:description] = normalized_optional_text(attributes[:description]) if attributes.key?(:description)
          update_record(
            record: scoped_record(ProductRecord, scope:, id:),
            expected_version:,
            permitted:,
            target_type: "catalog.product",
            operation: operation(:product_update)
          )
        end

        def create_variant(scope:, attributes:)
          validate_scope!(scope)
          product = scoped_record(ProductRecord, scope:, id: attributes.fetch(:product_id))
          record = ProductVariantRecord.create!(
            brand_id: scope.brand_id,
            product_id: product.id,
            code: canonical_code(attributes.fetch(:code)),
            name: normalized_name(attributes.fetch(:name)),
            position: integer(attributes.fetch(:position, 0)),
            lifecycle_status: "draft",
            is_default: false,
            customer_visible: boolean(attributes.fetch(:customer_visible, false))
          )
          created_change(record, "catalog.variant", operation(:variant_create))
        rescue KeyError, ArgumentError => error
          raise_validation(error)
        rescue ActiveRecord::RecordInvalid => error
          raise_record_validation(error)
        rescue ActiveRecord::RecordNotUnique
          raise Errors::Conflict
        end

        def update_variant(scope:, id:, attributes:, expected_version:)
          permitted = {}
          permitted[:name] = normalized_name(attributes[:name]) if attributes.key?(:name)
          permitted[:position] = integer(attributes[:position]) if attributes.key?(:position)
          permitted[:customer_visible] = boolean(attributes[:customer_visible]) if attributes.key?(:customer_visible)
          update_record(
            record: scoped_record(ProductVariantRecord, scope:, id:),
            expected_version:,
            permitted:,
            target_type: "catalog.variant",
            operation: operation(:variant_update)
          )
        end

        def lifecycle_status(type:, scope:, id:)
          scoped_record(TYPE_RECORDS.fetch(type), scope:, id:).lifecycle_status
        rescue KeyError
          raise Errors::ValidationFailed, { type: [ "is unsupported" ] }
        end

        def transition(type:, scope:, id:, target:, action:, reason:, expected_version:)
          record = scoped_record(TYPE_RECORDS.fetch(type), scope:, id:)
          before = serialize(record)
          enforce_version!(record, expected_version)
          record.update!(lifecycle_status: target)
          Change.new(
            target_type: "catalog.#{type}",
            target_id: record.id,
            operation: operation(:"#{type}_transition"),
            before_state: before,
            after_state: serialize(record),
            reason:,
            record: serialize(record)
          )
        rescue ActiveRecord::StaleObjectError
          raise Errors::StaleRecord
        rescue ActiveRecord::RecordInvalid => error
          raise_record_validation(error)
        rescue ActiveRecord::StatementInvalid => error
          raise Errors::Conflict, cause: error
        end

        def create_modifier_group(scope:, attributes:)
          validate_scope!(scope)
          record = ModifierGroupRecord.create!(
            brand_id: scope.brand_id,
            code: canonical_code(attributes.fetch(:code)),
            name: normalized_name(attributes.fetch(:name)),
            minimum_selections: integer(attributes.fetch(:minimum_selections)),
            maximum_selections: integer(attributes.fetch(:maximum_selections)),
            position: integer(attributes.fetch(:position, 0)),
            lifecycle_status: "draft"
          )
          created_change(record, "catalog.modifier_group", operation(:modifier_group_create))
        rescue KeyError, ArgumentError => error
          raise_validation(error)
        rescue ActiveRecord::RecordInvalid => error
          raise_record_validation(error)
        rescue ActiveRecord::RecordNotUnique
          raise Errors::Conflict
        end

        def update_modifier_group(scope:, id:, attributes:, expected_version:)
          permitted = {}
          permitted[:name] = normalized_name(attributes[:name]) if attributes.key?(:name)
          %i[minimum_selections maximum_selections position].each do |key|
            permitted[key] = integer(attributes[key]) if attributes.key?(key)
          end
          update_record(
            record: scoped_record(ModifierGroupRecord, scope:, id:), expected_version:, permitted:,
            target_type: "catalog.modifier_group", operation: operation(:modifier_group_update)
          )
        end

        def create_modifier_option(scope:, attributes:)
          validate_scope!(scope)
          group = scoped_record(ModifierGroupRecord, scope:, id: attributes.fetch(:modifier_group_id))
          record = ModifierOptionRecord.create!(
            brand_id: scope.brand_id,
            modifier_group_id: group.id,
            code: canonical_code(attributes.fetch(:code)),
            name: normalized_name(attributes.fetch(:name)),
            position: integer(attributes.fetch(:position, 0)),
            lifecycle_status: "draft"
          )
          created_change(record, "catalog.modifier_option", operation(:modifier_option_create))
        rescue KeyError, ArgumentError => error
          raise_validation(error)
        rescue ActiveRecord::RecordInvalid => error
          raise_record_validation(error)
        rescue ActiveRecord::RecordNotUnique
          raise Errors::Conflict
        end

        def update_modifier_option(scope:, id:, attributes:, expected_version:)
          permitted = {}
          permitted[:name] = normalized_name(attributes[:name]) if attributes.key?(:name)
          permitted[:position] = integer(attributes[:position]) if attributes.key?(:position)
          update_record(
            record: scoped_record(ModifierOptionRecord, scope:, id:), expected_version:, permitted:,
            target_type: "catalog.modifier_option", operation: operation(:modifier_option_update)
          )
        end

        def upsert_modifier_application(scope:, attributes:)
          validate_scope!(scope)
          group = scoped_record(ModifierGroupRecord, scope:, id: attributes.fetch(:modifier_group_id))
          product = scoped_record(ProductRecord, scope:, id: attributes.fetch(:product_id))
          variant_id = attributes[:variant_id]
          scoped_record(ProductVariantRecord, scope:, id: variant_id) if variant_id
          record = ModifierApplicationRecord.find_or_initialize_by(
            brand_id: scope.brand_id,
            modifier_group_id: group.id,
            product_id: product.id,
            variant_id:
          )
          before = record.persisted? ? serialize(record) : nil
          record.assign_attributes(
            enabled: boolean(attributes.fetch(:enabled)),
            position: integer(attributes.fetch(:position, 0))
          )
          mutation_required = record.has_changes_to_save?
          record.save!
          capture_no_op_runtime_evidence!(record) unless mutation_required
          changed(record, "catalog.modifier_application", operation(:modifier_application_upsert), before:)
        rescue KeyError, ArgumentError => error
          raise_validation(error)
        rescue ActiveRecord::RecordInvalid => error
          raise_record_validation(error)
        end

        def create_price(scope:, actor_id:, attributes:)
          validate_branch_scope!(scope)
          canonical_uuid(actor_id)
          variant = scoped_record(ProductVariantRecord, scope:, id: attributes.fetch(:variant_id))
          request_id = opaque_idempotency_key(attributes.fetch(:creation_request_id))
          normalized = normalized_price_creation(scope:, actor_id:, variant:, attributes:)
          fingerprint = price_creation_fingerprint(normalized)
          existing = PriceVersionRecord.find_by(
            organization_id: scope.organization_id,
            created_by_actor_id: actor_id,
            creation_request_id: request_id
          )
          return replay_price(existing, fingerprint:) if existing

          id = SecureRandom.uuid
          creation_result = normalized.merge(
            id:,
            creation_request_id: request_id,
            currency_code: "VND",
            lifecycle_status: "draft",
            submitted_at: nil,
            published_at: nil,
            cancelled_at: nil,
            publication_decision_reference: nil,
            lock_version: 0
          )
          creation_result[:amount_minor] = normalized.fetch(:amount_minor).to_s
          creation_result[:effective_from] = normalized.fetch(:effective_from).utc.iso8601(6)
          creation_result[:effective_until] = normalized[:effective_until]&.utc&.iso8601(6)
          record = PriceVersionRecord.create_or_find_by!(
            organization_id: scope.organization_id,
            created_by_actor_id: actor_id,
            creation_request_id: request_id
          ) do |candidate|
            candidate.assign_attributes(
              **normalized.except(:organization_id),
              id:,
              currency_code: "VND",
              lifecycle_status: "draft",
              creation_request_fingerprint: fingerprint,
              creation_result:
            )
          end
          return replay_price(record, fingerprint:) unless record.id == id

          created_change(record, "catalog.price_version", operation(:price_create))
        rescue KeyError, ArgumentError => error
          raise_validation(error)
        rescue ActiveRecord::RecordInvalid => error
          raise_record_validation(error)
        end

        def update_price(scope:, id:, attributes:, expected_version:)
          record = scoped_price(scope:, id:)
          permitted = {}
          permitted[:amount_minor] = integer(attributes[:amount_minor]) if attributes.key?(:amount_minor)
          permitted[:effective_from] = time(attributes[:effective_from]) if attributes.key?(:effective_from)
          permitted[:effective_until] = optional_time(attributes[:effective_until]) if attributes.key?(:effective_until)
          update_record(
            record:, expected_version:, permitted:,
            target_type: "catalog.price_version", operation: operation(:price_update)
          )
        end

        def submit_price(scope:, id:, expected_version:, at:)
          transition_price(
            scope:, id:, expected_version:,
            attributes: { lifecycle_status: "submitted", submitted_at: at },
            operation: operation(:price_submit)
          )
        end

        def publish_price(scope:, id:, expected_version:, at:, publication_decision_reference:)
          transition_price(
            scope:, id:, expected_version:,
            attributes: {
              lifecycle_status: "published",
              published_at: at,
              publication_decision_reference: canonical_uuid(publication_decision_reference)
            },
            operation: operation(:price_publish)
          )
        rescue ActiveRecord::StatementInvalid => error
          raise Errors::Conflict, cause: error
        end

        def price_status(scope:, id:)
          scoped_price(scope:, id:).lifecycle_status
        end

        def cancel_price(scope:, id:, expected_version:, reason:, at:, operation:)
          record = scoped_price(scope:, id:)
          update_record(
            record:,
            expected_version:,
            permitted: { lifecycle_status: "cancelled", cancelled_at: at },
            target_type: "catalog.price_version",
            operation: operation(operation),
            reason:
          )
        rescue ActiveRecord::StatementInvalid => error
          raise Errors::Conflict, cause: error
        end

        def upsert_assortment(scope:, attributes:, menu_transition:)
          validate_branch_scope!(scope)
          variant = scoped_record(ProductVariantRecord, scope:, id: attributes.fetch(:variant_id))
          record = BranchAssortmentRecord.find_or_initialize_by(
            branch_id: scope.branch_id,
            variant_id: variant.id
          )
          before = record.persisted? ? serialize(record) : nil
          record.assign_attributes(
            organization_id: scope.organization_id,
            brand_id: scope.brand_id,
            included: boolean(attributes.fetch(:included)),
            available: boolean(attributes.fetch(:available)),
            position: integer(attributes.fetch(:position, 0))
          )
          enforce_version!(record, attributes[:expected_version]) if record.persisted?
          mutation_required = record.has_changes_to_save?
          record.save!
          capture_no_op_runtime_evidence!(record) unless mutation_required
          apply_menu_transition(scope, menu_transition)
          changed(record, "catalog.branch_assortment", operation(:assortment_upsert), before:)
        rescue KeyError, ArgumentError => error
          raise_validation(error)
        rescue ActiveRecord::RecordInvalid => error
          raise_record_validation(error)
        end

        def transition_availability(scope:, attributes:)
          validate_branch_scope!(scope)
          record = BranchAssortmentRecord.lock.find_by!(
            id: canonical_uuid(attributes.fetch(:id)),
            organization_id: scope.organization_id,
            brand_id: scope.brand_id,
            branch_id: scope.branch_id,
            variant_id: canonical_uuid(attributes.fetch(:variant_id)),
            included: true
          )
          enforce_version!(record, integer(attributes.fetch(:expected_version)))
          decision = Domain::Services::BranchAvailabilityTransition.new.evaluate(
            current_available: record.available,
            requested_available: boolean(attributes.fetch(:available)),
            reason: attributes[:reason]
          )
          before = serialize(record)
          previous = record.available
          record.update!(available: attributes.fetch(:available))
          BranchAvailabilityEventRecord.create!(
            id: canonical_uuid(attributes.fetch(:event_id)),
            organization_id: scope.organization_id,
            branch_id: scope.branch_id,
            catalog_branch_assortment_id: record.id,
            catalog_variant_id: record.variant_id,
            previous_available: previous,
            available: record.available,
            reason: decision.fetch(:reason),
            expected_restored_at: record.available ? nil : optional_time(attributes[:expected_restored_at]),
            actor_id: canonical_uuid(attributes.fetch(:actor_id)),
            idempotency_key: opaque_idempotency_key(attributes.fetch(:idempotency_key)),
            occurred_at: time(attributes.fetch(:occurred_at)),
            created_at: time(attributes.fetch(:occurred_at))
          )
          changed(
            record,
            "catalog.branch_assortment",
            operation(:availability_transition),
            before:,
            reason: decision.fetch(:reason) || "availability restored"
          )
        rescue ActiveRecord::RecordNotFound
          raise Errors::ResourceNotFound
        rescue KeyError, ArgumentError => error
          raise_validation(error)
        rescue ActiveRecord::RecordInvalid => error
          raise_record_validation(error)
        rescue ActiveRecord::RecordNotUnique
          raise Errors::Conflict
        end

        def publish_menu(scope:, expected_version:, at:)
          validate_branch_scope!(scope)
          record = BranchMenuRecord.lock.find_or_initialize_by(branch_id: scope.branch_id)
          before = record.persisted? ? serialize(record) : nil
          enforce_version!(record, expected_version) if record.persisted?
          record.assign_attributes(
            organization_id: scope.organization_id,
            brand_id: scope.brand_id,
            publication_status: "published",
            published_at: at,
            publication_revision: record.publication_revision.to_i + 1
          )
          record.save!
          changed(record, "catalog.branch_menu", operation(:menu_publish), before:)
        rescue ActiveRecord::RecordInvalid => error
          raise_record_validation(error)
        end

        def branch_menu_commercial_facts(scope:, at:)
          validate_branch_scope!(scope)
          BranchAssortmentRecord.where(
            organization_id: scope.organization_id,
            brand_id: scope.brand_id,
            branch_id: scope.branch_id,
            included: true,
            available: true
          ).lock.order(:id).map do |item|
            variant = ProductVariantRecord.includes(product: :category).find_by!(
              id: item.variant_id,
              brand_id: scope.brand_id
            )
            Domain::Services::BranchMenuCommercialCompleteness::EntryFacts.new(
              category_status: variant.product.category.lifecycle_status,
              product_status: variant.product.lifecycle_status,
              variant_status: variant.lifecycle_status,
              effective_published_price: PriceVersionRecord.where(
                organization_id: scope.organization_id,
                brand_id: scope.brand_id,
                branch_id: scope.branch_id,
                variant_id: variant.id,
                lifecycle_status: "published"
              ).where("effective_from <= ?", at)
                .where("effective_until IS NULL OR effective_until > ?", at).exists?,
              modifier_groups: modifier_group_facts(variant)
            )
          end.freeze
        rescue ActiveRecord::RecordNotFound
          raise Errors::ResourceNotFound
        end

        private

        def modifier_groups(scope, truncated)
          bounded_records(
            ModifierGroupRecord.where(brand_id: scope.brand_id).order(:position, :id),
            :modifier_groups,
            truncated
          ).map do |record|
            serialize(record).merge(
              options: serialized_collection(
                record.modifier_options.order(:position, :id),
                :modifier_options_per_group,
                truncated
              )
            )
          end
        end

        def price_versions(scope, truncated)
          return [] unless scope.branch_id

          bounded_records(
            PriceVersionRecord.where(
              organization_id: scope.organization_id,
              brand_id: scope.brand_id,
              branch_id: scope.branch_id
            ).order(effective_from: :desc, id: :desc),
            :price_versions,
            truncated
          ).map do |record|
            serialize(record).merge(
              creation_provenance_status: record.creation_provenance_status
            ).freeze
          end
        end

        def branch_assortment(scope, truncated)
          return [] unless scope.branch_id

          serialized_collection(
            BranchAssortmentRecord.where(
              organization_id: scope.organization_id,
              brand_id: scope.brand_id,
              branch_id: scope.branch_id
            ).order(:position, :id),
            :branch_assortment,
            truncated
          )
        end

        def branch_menu(scope)
          return unless scope.branch_id

          record = BranchMenuRecord.find_by(
            organization_id: scope.organization_id,
            brand_id: scope.brand_id,
            branch_id: scope.branch_id
          )
          serialize(record) if record
        end

        def update_record(record:, expected_version:, permitted:, target_type:, operation:, reason: nil)
          before = serialize(record)
          enforce_version!(record, expected_version)
          record.assign_attributes(permitted)
          mutation_required = record.has_changes_to_save?
          record.save!
          capture_no_op_runtime_evidence!(record) unless mutation_required
          changed(record, target_type, operation, before:, reason:)
        rescue ArgumentError => error
          raise_validation(error)
        rescue ActiveRecord::StaleObjectError
          raise Errors::StaleRecord
        rescue ActiveRecord::RecordInvalid => error
          raise_record_validation(error)
        end

        def transition_price(scope:, id:, expected_version:, attributes:, operation:)
          record = scoped_price(scope:, id:)
          update_record(
            record:, expected_version:, permitted: attributes,
            target_type: "catalog.price_version", operation:
          )
        end

        def replay_price(existing, fingerprint:)
          raise Errors::Conflict unless existing.creation_request_fingerprint == fingerprint

          state = existing.creation_result.deep_symbolize_keys
          Change.new(
            target_type: "catalog.price_version",
            target_id: existing.id,
            operation: operation(:price_create),
            before_state: state,
            after_state: state,
            reason: nil,
            record: state
          )
        end

        def normalized_price_creation(scope:, actor_id:, variant:, attributes:)
          {
            organization_id: scope.organization_id,
            brand_id: scope.brand_id,
            branch_id: scope.branch_id,
            created_by_actor_id: actor_id,
            variant_id: variant.id,
            amount_minor: integer(attributes.fetch(:amount_minor)),
            effective_from: time(attributes.fetch(:effective_from)),
            effective_until: optional_time(attributes[:effective_until])
          }
        end

        def price_creation_fingerprint(attributes)
          canonical = attributes.sort.map do |key, value|
            value.is_a?(Time) ? value.utc.iso8601(6) : value
          end
          Digest::SHA256.hexdigest(canonical.map { |value| value.nil? ? "<null>" : value.to_s }.join("\u001F"))
        end

        def modifier_group_facts(variant)
          applications = ModifierApplicationRecord.where(
            brand_id: variant.brand_id,
            product_id: variant.product_id,
            enabled: true
          ).where("variant_id IS NULL OR variant_id = ?", variant.id)
          applications.map do |application|
            group = ModifierGroupRecord.find_by!(
              id: application.modifier_group_id,
              brand_id: variant.brand_id
            )
            Domain::Services::BranchMenuCommercialCompleteness::ModifierGroupFacts.new(
              status: group.lifecycle_status,
              minimum_selections: group.minimum_selections,
              maximum_selections: group.maximum_selections,
              active_options: group.modifier_options.where(lifecycle_status: "active").count
            )
          end.freeze
        end

        def apply_menu_transition(scope, transition)
          record = BranchMenuRecord.lock.find_or_initialize_by(branch_id: scope.branch_id)
          record.assign_attributes(
            organization_id: scope.organization_id,
            brand_id: scope.brand_id,
            publication_status: transition.status.to_s,
            published_at: transition.published_at
          )
          record.save!
        end

        def capture_no_op_runtime_evidence!(record)
          record.class.where(id: record.id).update_all(
            lock_version: Arel.sql("lock_version")
          )
          record.reload
        end

        def scoped_price(scope:, id:)
          validate_branch_scope!(scope)
          PriceVersionRecord.find_by!(
            id:,
            organization_id: scope.organization_id,
            brand_id: scope.brand_id,
            branch_id: scope.branch_id
          )
        rescue ActiveRecord::RecordNotFound
          raise Errors::ResourceNotFound
        end

        def scoped_record(record_class, scope:, id:)
          validate_scope!(scope)
          record_class.find_by!(id:, brand_id: scope.brand_id)
        rescue ActiveRecord::RecordNotFound
          raise Errors::ResourceNotFound
        end

        def validate_scope!(scope)
          unless scope.is_a?(Scope) && canonical_uuid(scope.organization_id) && canonical_uuid(scope.brand_id)
            raise Errors::ResourceNotFound
          end
        end

        def validate_branch_scope!(scope)
          validate_scope!(scope)
          canonical_uuid(scope.branch_id)
        rescue ArgumentError
          raise Errors::ResourceNotFound
        end

        def created_change(record, target_type, operation)
          changed(record, target_type, operation, before: nil)
        end

        def changed(record, target_type, operation, before:, reason: nil)
          state = serialize(record)
          Change.new(
            target_type:,
            target_id: record.id,
            operation:,
            before_state: before,
            after_state: state,
            reason:,
            record: state
          )
        end

        def serialize(record)
          state = record.attributes.except(
            "created_at", "updated_at", "creation_request_fingerprint", "creation_result"
          ).transform_keys(&:to_sym)
          state[:amount_minor] = state[:amount_minor].to_s if record.is_a?(PriceVersionRecord)
          state.freeze
        end

        def operation(key)
          Application::OperationRegistry.fetch(key).code
        end

        def serialized_collection(relation, key, truncated)
          bounded_records(relation, key, truncated).map { |record| serialize(record) }
        end

        def bounded_records(relation, key, truncated)
          limit = COLLECTION_LIMITS.fetch(key)
          records = relation.limit(limit + 1).to_a
          truncated << key if records.length > limit
          records.first(limit)
        end

        def enforce_version!(record, expected_version)
          unless expected_version.instance_of?(Integer) && record.lock_version == expected_version
            raise Errors::StaleRecord
          end
        end

        def canonical_code(value) = Domain::ValueObjects::CatalogCode.new(value).to_s

        def canonical_uuid(value)
          unless value.is_a?(String) && value.match?(Application::Contracts::AdministrationAuthorization::UUID_PATTERN)
            raise ArgumentError, "must be a canonical UUID"
          end
          value
        end

        def opaque_idempotency_key(value)
          unless value.instance_of?(String) && value.length.between?(16, 200) && value.match?(/\A[\x21-\x7E]+\z/)
            raise ArgumentError, "idempotency key is invalid"
          end

          value
        end

        def normalized_name(value)
          unless value.is_a?(String) && value.strip.present?
            raise ArgumentError, "name must be nonblank"
          end
          value.strip
        end

        def normalized_optional_text(value)
          return if value.nil?
          raise ArgumentError, "description must be a String" unless value.is_a?(String)

          value.strip.presence
        end

        def integer(value)
          raise ArgumentError, "must be an integer" unless value.instance_of?(Integer)
          value
        end

        def boolean(value)
          return value if true.equal?(value) || false.equal?(value)

          raise ArgumentError, "must be a boolean"
        end

        def time(value)
          raise ArgumentError, "must be a Time" unless value.instance_of?(Time)
          value
        end

        def optional_time(value) = value.nil? ? nil : time(value)

        def raise_validation(error)
          raise Errors::ValidationFailed, { base: [ error.message ] }
        end

        def raise_record_validation(error)
          raise Errors::ValidationFailed, error.record.errors.to_hash
        end
      end
    end
  end
end
