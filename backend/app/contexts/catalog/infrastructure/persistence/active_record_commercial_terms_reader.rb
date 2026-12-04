require "securerandom"

module Catalog
  module Infrastructure
    module Persistence
      class ActiveRecordCommercialTermsReader
        include Application::Ports::CommercialTermsReader

        Result = Application::Ports::CommercialTermsReader::Result
        Contracts = Application::Contracts

        def initialize(failure_reference_generator: -> { SecureRandom.uuid })
          @failure_reference_generator = failure_reference_generator
        end

        def read(scope:, variant_reference:, at:)
          validate_input!(scope, variant_reference, at)
          variant = ProductVariantRecord.includes(product: :category).find_by(
            id: variant_reference.value,
            brand_id: scope.brand_id
          )
          return Result.not_found unless variant

          price = effective_price(scope, variant, at)
          return Result.inconsistent if price == :inconsistent

          assortment = BranchAssortmentRecord.find_by(
            organization_id: scope.organization_id,
            brand_id: scope.brand_id,
            branch_id: scope.branch_id,
            variant_id: variant.id
          )
          menu = BranchMenuRecord.find_by(
            organization_id: scope.organization_id,
            brand_id: scope.brand_id,
            branch_id: scope.branch_id
          )
          groups, configuration_valid = modifier_groups(variant)

          Result.found(
            Contracts::CommercialTermsSnapshot.new(
              variant_id: variant.id,
              branch_id: scope.branch_id,
              category_id: variant.product.category_id,
              category_name: variant.product.category.name,
              category_active: variant.product.category.lifecycle_status == "active",
              product_id: variant.product_id,
              product_name: variant.product.name,
              product_active: variant.product.lifecycle_status == "active",
              variant_name: variant.name,
              variant_active: variant.lifecycle_status == "active",
              assigned_to_branch: assortment&.included == true,
              branch_available: assortment&.included == true && assortment.available == true,
              published_menu: menu&.publication_status == "published",
              menu_revision: menu&.publication_revision || 0,
              price:,
              modifier_groups: groups,
              modifier_configuration_valid: configuration_valid
            )
          )
        rescue ActiveRecord::ConnectionTimeoutError,
          ActiveRecord::ConnectionFailed,
          ActiveRecord::AdapterTimeout,
          ActiveRecord::StatementTimeout
          Result.unavailable(
            Contracts::SafeFailureReference.new(@failure_reference_generator.call)
          )
        end

        private

        def validate_input!(scope, variant_reference, at)
          unless scope.instance_of?(Contracts::CatalogScope) && scope.branch_id &&
              variant_reference.instance_of?(Contracts::VariantReference) && at.instance_of?(Time)
            raise ArgumentError, "commercial terms require typed Branch scope, Variant, and Time"
          end
        end

        def effective_price(scope, variant, at)
          records = PriceVersionRecord.where(
            organization_id: scope.organization_id,
            brand_id: scope.brand_id,
            branch_id: scope.branch_id,
            variant_id: variant.id,
            lifecycle_status: "published"
          ).where("effective_from <= ?", at)
            .where("effective_until IS NULL OR effective_until > ?", at)
            .order(effective_from: :desc, id: :desc)
            .limit(2)
            .to_a
          return if records.empty?
          return :inconsistent unless records.one?

          record = records.first
          Contracts::EffectiveVariantPrice.new(
            variant_id: variant.id,
            branch_id: scope.branch_id,
            price_version_id: record.id,
            amount: record.amount_minor,
            currency_code: record.currency_code,
            effective_from: record.effective_from,
            resolved_at: at,
            publication_decision_reference: record.publication_decision_reference
          )
        end

        def modifier_groups(variant)
          applications = ModifierApplicationRecord.where(
            brand_id: variant.brand_id,
            product_id: variant.product_id,
            enabled: true,
            variant_id: [ nil, variant.id ]
          ).order(:position, :id).to_a
          ordered_applications = applications.index_by(&:modifier_group_id).values
          groups_by_id = ModifierGroupRecord.where(
            brand_id: variant.brand_id,
            id: ordered_applications.map(&:modifier_group_id)
          ).includes(:modifier_options).index_by(&:id)

          valid = ordered_applications.all? do |application|
            group = groups_by_id[application.modifier_group_id]
            group && group.lifecycle_status == "active" &&
              active_options(group).length >= group.minimum_selections
          end
          groups = ordered_applications.filter_map do |application|
            group = groups_by_id[application.modifier_group_id]
            next unless group&.lifecycle_status == "active"

            Contracts::CommercialModifierGroup.new(
              id: group.id,
              code: group.code,
              name: group.name,
              minimum_selections: group.minimum_selections,
              maximum_selections: group.maximum_selections,
              position: application.position,
              options: active_options(group).map do |option|
                Contracts::CommercialModifierOption.new(
                  id: option.id,
                  code: option.code,
                  name: option.name,
                  position: option.position
                )
              end
            )
          end
          [ groups.freeze, valid ]
        end

        def active_options(group)
          group.modifier_options.select { |option| option.lifecycle_status == "active" }
            .sort_by { |option| [ option.position, option.id ] }
        end
      end
    end
  end
end
