module AccessControl
  module Domain
    module RoleCatalogue
      Role = Data.define(
        :key,
        :name,
        :description,
        :parent_key,
        :direct_capabilities,
        :report_grants
      ) do
        def initialize(**attributes)
          super(**attributes.merge(
            direct_capabilities: attributes.fetch(:direct_capabilities).freeze,
            report_grants: attributes.fetch(:report_grants, []).map(&:freeze).freeze
          ))
          freeze
        end
      end

      STAFF_CAPABILITIES = %w[
        pos.catalog.menu.read pos.catalog.availability.read
        pos.orders.read pos.orders.create pos.orders.update pos.orders.confirm pos.orders.hold
        pos.orders.exceptions.read pos.orders.cancel
        pos.payments.read pos.payments.cash.confirm pos.payments.evidence.submit
        pos.cash.sessions.read pos.cash.sessions.open pos.cash.sessions.count
        pos.cash.sessions.handover pos.cash.movements.execute
        pos.preparation.dispatch.read pos.preparation.work.read pos.preparation.work.execute
        pos.preparation.handoff.read pos.preparation.handoff.execute
        pos.print_jobs.read pos.print_jobs.execute
        pos.preparation.remakes.read pos.preparation.remakes.request
        pos.preparation.remakes.execute
        pos.inventory.read pos.inventory.record
        pos.customers.read pos.customers.register pos.customers.associate
        pos.customers.service pos.loyalty.read pos.loyalty.redeem
      ].freeze

      MANAGER_DIRECT_CAPABILITIES = %w[
        pos.catalog.availability.manage
        pos.orders.history.read
        pos.orders.cancel.approve pos.orders.exceptions.close
        pos.payments.bank.observe pos.payments.review.read
        pos.payments.reconciliation.approve pos.payments.refund.request
        pos.payments.refund.approve pos.payments.refund.execute
        pos.cash.sessions.close pos.cash.sessions.force_close
        pos.cash.discrepancies.dispose pos.cash.movements.authorize
        pos.preparation.dispatch.recover pos.preparation.dispatch.retry
        pos.preparation.remakes.approve
        pos.reporting.daily_close.read pos.reporting.daily_close.prepare
        pos.reporting.daily_close.finalize
        pos.inventory.manage pos.inventory.approve pos.inventory.cost.read
        pos.customers.manage
        pos.loyalty.adjust.request pos.loyalty.adjust.approve
        catalog.read catalog.category.manage catalog.product.manage
        catalog.variant.manage catalog.modifier.manage catalog.price.manage
        catalog.branch_assortment.manage catalog.branch_menu.publish
      ].freeze

      DEFAULT_ROLES = [
        Role.new(
          key: "staff",
          name: "Nhân viên",
          description: "Bán hàng và xử lý đơn tại các chi nhánh được phân công.",
          parent_key: nil,
          direct_capabilities: STAFF_CAPABILITIES,
          report_grants: []
        ),
        Role.new(
          key: "manager",
          name: "Quản lý",
          description: "Quản lý vận hành, thực đơn và mọi quyền của Nhân viên.",
          parent_key: "staff",
          direct_capabilities: MANAGER_DIRECT_CAPABILITIES,
          report_grants: [
            { report_category: "all", period_scope: "daily", branch_scope: "current_branch" },
            {
              report_category: "inventory_cost",
              period_scope: "custom",
              branch_scope: "current_branch"
            }
          ]
        )
      ].freeze
      BY_KEY = DEFAULT_ROLES.to_h { |role| [ role.key, role ] }.freeze

      module_function

      def default_roles = DEFAULT_ROLES

      def fetch(key) = BY_KEY.fetch(key)

      def effective_capabilities(key)
        role = fetch(key)
        inherited = role.parent_key ? effective_capabilities(role.parent_key) : []
        (inherited + role.direct_capabilities).uniq.freeze
      end

      def owner_capabilities = PermissionCatalogue.identifiers
    end
  end
end
