module Catalog
  module Application
    module OperationRegistry
      Entry = Data.define(:key, :code, :capability, :target_type, :runtime_permitted)

      DEFINITIONS = [
        [ :category_create, "category_create", "catalog.category.manage", "catalog.category", true ],
        [ :category_update, "category_update", "catalog.category.manage", "catalog.category", true ],
        [ :category_transition, "category_transition", "catalog.category.manage", "catalog.category", true ],
        [ :product_create, "product_create", "catalog.product.manage", "catalog.product", true ],
        [ :product_update, "product_update", "catalog.product.manage", "catalog.product", true ],
        [ :variant_create, "variant_create", "catalog.variant.manage", "catalog.variant", true ],
        [ :variant_update, "variant_update", "catalog.variant.manage", "catalog.variant", true ],
        [ :variant_transition, "variant_transition", "catalog.variant.manage", "catalog.variant", true ],
        [ :modifier_group_create, "modifier_group_create", "catalog.modifier.manage", "catalog.modifier_group", true ],
        [ :modifier_group_update, "modifier_group_update", "catalog.modifier.manage", "catalog.modifier_group", true ],
        [ :modifier_group_transition, "modifier_group_transition", "catalog.modifier.manage", "catalog.modifier_group", true ],
        [ :modifier_option_create, "modifier_option_create", "catalog.modifier.manage", "catalog.modifier_option", true ],
        [ :modifier_option_update, "modifier_option_update", "catalog.modifier.manage", "catalog.modifier_option", true ],
        [ :modifier_option_transition, "modifier_option_transition", "catalog.modifier.manage", "catalog.modifier_option", true ],
        [ :modifier_application_upsert, "modifier_application_upsert", "catalog.modifier.manage", "catalog.modifier_application", true ],
        [ :price_create, "price_create", "catalog.price.manage", "catalog.price_version", true ],
        [ :price_update, "price_update", "catalog.price.manage", "catalog.price_version", true ],
        [ :price_submit, "price_submit", "catalog.price.manage", "catalog.price_version", true ],
        [ :price_publish, "price_publish", "catalog.price.publish", "catalog.price_version", false ],
        [ :price_cancel, "price_cancel", "catalog.price.manage", "catalog.price_version", true ],
        [ :price_cancel_published, "price_cancel_published", "catalog.price.publish", "catalog.price_version", false ],
        [ :assortment_upsert, "assortment_upsert", "catalog.branch_assortment.manage", "catalog.branch_assortment", true ],
        [ :availability_transition, "availability_transition", "pos.catalog.availability.manage", "catalog.branch_assortment", true ],
        [ :menu_publish, "menu_publish", "catalog.branch_menu.publish", "catalog.branch_menu", true ]
      ].freeze

      ENTRIES = DEFINITIONS.to_h do |key, code, capability, target_type, runtime_permitted|
        [ key, Entry.new(key:, code:, capability:, target_type:, runtime_permitted:) ]
      end.freeze
      BY_CODE = ENTRIES.values.to_h { |entry| [ entry.code, entry ] }.freeze

      module_function

      def fetch(key)
        ENTRIES.fetch(key)
      end

      def fetch_code(code)
        BY_CODE.fetch(code)
      end

      def keys
        ENTRIES.keys
      end

      def runtime_codes
        ENTRIES.values.select(&:runtime_permitted).map(&:code).freeze
      end
    end
  end
end
