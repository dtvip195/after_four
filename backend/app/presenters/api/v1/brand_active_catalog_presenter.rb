module Api
  module V1
    class BrandActiveCatalogPresenter
      def self.render(page:, brand_id:, branch_id:)
        {
          type: "brand_active_catalog",
          id: brand_id,
          attributes: {
            brand_id: brand_id,
            derived_from_branch_id: branch_id,
            limitations: {
              branch_assortment: "not_established",
              sellability: "not_established",
              stock_availability: "not_established",
              publication_status: "not_established"
            },
            products: page.products.map { |product| product_payload(product) }
          }
        }
      end

      def self.product_payload(product)
        {
          id: product.id,
          category: {
            id: product.category_id,
            code: product.category_code,
            name: product.category_name,
            position: product.category_position
          },
          code: product.code,
          name: product.name,
          description: product.description,
          variants: product.variants.map do |variant|
            {
              id: variant.id,
              code: variant.code,
              name: variant.name,
              position: variant.position,
              default: variant.default,
              customer_visible: variant.customer_visible
            }
          end,
          pricing_status: product.pricing_status.to_s
        }
      end
      private_class_method :product_payload
    end
  end
end
