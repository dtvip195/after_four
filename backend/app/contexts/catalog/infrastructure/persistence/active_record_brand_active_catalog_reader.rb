require "securerandom"

module Catalog
  module Infrastructure
    module Persistence
      class ActiveRecordBrandActiveCatalogReader
        include Application::Ports::BrandActiveCatalogReader

        MAX_VARIANTS_PER_PAGE = 1_000

        Reader = Application::Ports::BrandActiveCatalogReader
        Result = Reader::Result
        ProductFact = Reader::ProductFact
        VariantFact = Reader::VariantFact
        BrandReference = Application::Contracts::BrandReference
        CategoryReference = Application::Contracts::CategoryReference
        SafeFailureReference = Application::Contracts::SafeFailureReference

        def initialize(
          product_record_class: ProductRecord,
          variant_record_class: ProductVariantRecord,
          failure_reference_generator: -> { SecureRandom.uuid }
        )
          @product_record_class = product_record_class
          @variant_record_class = variant_record_class
          @failure_reference_generator = failure_reference_generator
        end

        def read(brand_reference:, category_reference:, cursor:, limit:)
          validate_input!(brand_reference, category_reference, cursor, limit)
          relation = active_products(brand_reference, category_reference)
          relation = after_cursor(relation, cursor) if cursor
          product_rows = page_rows(relation, limit)
          variant_rows = variant_rows(product_rows.map(&:first), brand_reference)
          return Result.inconsistent if variant_rows.length > MAX_VARIANTS_PER_PAGE
          variants = variant_rows.group_by { |row| row.fetch(1) }

          Result.found(products: map_products(product_rows, variants))
        rescue ActiveRecord::ConnectionTimeoutError,
          ActiveRecord::ConnectionFailed,
          ActiveRecord::AdapterTimeout,
          ActiveRecord::StatementTimeout
          Result.unavailable(SafeFailureReference.new(failure_reference_generator.call))
        end

        private

        attr_reader :product_record_class, :variant_record_class, :failure_reference_generator

        def validate_input!(brand_reference, category_reference, cursor, limit)
          unless brand_reference.instance_of?(BrandReference)
            raise ArgumentError, "brand_reference must be typed"
          end
          unless category_reference.nil? || category_reference.instance_of?(CategoryReference)
            raise ArgumentError, "category_reference must be typed or nil"
          end
          unless cursor.nil? || cursor.instance_of?(Application::Contracts::BrandActiveCatalogCursor)
            raise ArgumentError, "cursor must be typed or nil"
          end
          unless limit.is_a?(Integer) && limit.between?(1, Application::Contracts::BrandActiveCatalogPageRequest::MAX_LIMIT + 1)
            raise ArgumentError, "limit is invalid"
          end
        end

        def active_products(brand_reference, category_reference)
          relation = product_record_class
            .joins(:category)
            .where(brand_id: brand_reference.value, lifecycle_status: "active")
            .where(categories: { brand_id: brand_reference.value, lifecycle_status: "active" })
          category_reference ? relation.where(category_id: category_reference.value) : relation
        end

        def after_cursor(relation, cursor)
          relation.where(
            <<~SQL.squish,
              categories.position > :category_position
              OR (categories.position = :category_position AND products.name COLLATE "C" > :product_name)
              OR (
                categories.position = :category_position
                AND products.name COLLATE "C" = :product_name
                AND products.id > :product_id
              )
            SQL
            category_position: cursor.category_position,
            product_name: cursor.product_name,
            product_id: cursor.product_id
          )
        end

        def page_rows(relation, limit)
          relation
            .order("categories.position ASC", "products.name COLLATE \"C\" ASC", "products.id ASC")
            .limit(limit)
            .pluck(
              "products.id", "products.brand_id", "products.category_id",
              "categories.code", "categories.name", "categories.position",
              "products.code", "products.name", "products.description"
            )
        end

        def variant_rows(product_ids, brand_reference)
          return [] if product_ids.empty?

          variant_record_class
            .where(product_id: product_ids, brand_id: brand_reference.value, lifecycle_status: "active")
            .order(:product_id, :position, :id)
            .limit(MAX_VARIANTS_PER_PAGE + 1)
            .pluck(:id, :product_id, :brand_id, :code, :name, :position, :is_default, :customer_visible)
        end

        def map_products(product_rows, variants)
          product_rows.map do |row|
            id, brand_id, category_id, category_code, category_name, category_position,
              code, name, description = row
            ProductFact.new(
              id: id,
              brand_id: brand_id,
              category_id: category_id,
              category_code: category_code,
              category_name: category_name,
              category_position: category_position,
              code: code,
              name: name,
              description: description,
              variants: map_variants(variants.fetch(id, []))
            )
          end.freeze
        end

        def map_variants(rows)
          rows.map do |row|
            id, product_id, brand_id, code, name, position, default, customer_visible = row
            VariantFact.new(
              id: id,
              product_id: product_id,
              brand_id: brand_id,
              code: code,
              name: name,
              position: position,
              default: default,
              customer_visible: customer_visible
            )
          end.freeze
        end
      end
    end
  end
end
