module Identity
  module Domain
    module ValueObjects
      class OrganizationCapability
        attr_reader :value

        def self.resolve(value)
          return unless value.instance_of?(String)

          BY_VALUE[value]
        end

        def self.all = ALL

        def self.registered?(candidate)
          ALL.any? { |capability| capability.equal?(candidate) }
        end

        def self.inherited(_subclass)
          raise TypeError, "#{name} cannot be subclassed"
        end

        def initialize(value)
          @value = value.freeze
          freeze
        end

        def initialize_copy(_source)
          raise TypeError, "#{self.class.name} values cannot be copied"
        end

        WORKFORCE_EMPLOYEE_CREATE = new("workforce.employee.create")
        WORKFORCE_ASSIGNMENT_CREATE = new("workforce.assignment.create")
        WORKFORCE_ASSIGNMENT_TERMINATE = new("workforce.assignment.terminate")
        WORKFORCE_ASSIGNMENT_SUPERSEDE = new("workforce.assignment.supersede")
        AUDIT_ORGANIZATION_READ = new("audit.organization.read")
        AUDIT_ORGANIZATION_EXPORT = new("audit.organization.export")
        AUDIT_ORGANIZATION_INTEGRITY = new("audit.organization.integrity")
        CATALOG_READ = new("catalog.read")
        CATALOG_CATEGORY_MANAGE = new("catalog.category.manage")
        CATALOG_PRODUCT_MANAGE = new("catalog.product.manage")
        CATALOG_VARIANT_MANAGE = new("catalog.variant.manage")
        CATALOG_MODIFIER_MANAGE = new("catalog.modifier.manage")
        CATALOG_PRICE_MANAGE = new("catalog.price.manage")
        CATALOG_PRICE_PUBLISH = new("catalog.price.publish")
        CATALOG_BRANCH_ASSORTMENT_MANAGE = new("catalog.branch_assortment.manage")
        CATALOG_BRANCH_MENU_PUBLISH = new("catalog.branch_menu.publish")

        ALL = [
          WORKFORCE_EMPLOYEE_CREATE,
          WORKFORCE_ASSIGNMENT_CREATE,
          WORKFORCE_ASSIGNMENT_TERMINATE,
          WORKFORCE_ASSIGNMENT_SUPERSEDE,
          AUDIT_ORGANIZATION_READ,
          AUDIT_ORGANIZATION_EXPORT,
          AUDIT_ORGANIZATION_INTEGRITY,
          CATALOG_READ,
          CATALOG_CATEGORY_MANAGE,
          CATALOG_PRODUCT_MANAGE,
          CATALOG_VARIANT_MANAGE,
          CATALOG_MODIFIER_MANAGE,
          CATALOG_PRICE_MANAGE,
          CATALOG_PRICE_PUBLISH,
          CATALOG_BRANCH_ASSORTMENT_MANAGE,
          CATALOG_BRANCH_MENU_PUBLISH
        ].freeze
        BY_VALUE = ALL.to_h { |capability| [ capability.value, capability ] }.freeze

        private_class_method :new, :allocate
      end
    end
  end
end
