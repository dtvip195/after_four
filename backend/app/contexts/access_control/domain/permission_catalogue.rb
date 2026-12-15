module AccessControl
  module Domain
    module PermissionCatalogue
      OPERATIONAL_CAPABILITIES = %w[
        pos.catalog.menu.read
        pos.catalog.availability.read
        pos.catalog.availability.manage
        pos.orders.read
        pos.orders.create
        pos.orders.update
        pos.orders.confirm
        pos.orders.hold
        pos.orders.exceptions.read
        pos.orders.cancel
        pos.orders.cancel.approve
        pos.orders.exceptions.close
        pos.payments.read
        pos.payments.cash.confirm
        pos.payments.evidence.submit
        pos.payments.bank.observe
        pos.payments.review.read
        pos.payments.reconciliation.approve
        pos.payments.refund.request
        pos.payments.refund.approve
        pos.payments.refund.execute
        pos.cash.sessions.read
        pos.cash.sessions.open
        pos.cash.sessions.count
        pos.cash.sessions.handover
        pos.cash.sessions.close
        pos.cash.sessions.force_close
        pos.cash.discrepancies.dispose
        pos.cash.movements.authorize
        pos.cash.movements.execute
        pos.preparation.dispatch.read
        pos.preparation.dispatch.recover
        pos.preparation.dispatch.retry
        pos.preparation.work.read
        pos.preparation.work.execute
        pos.preparation.handoff.read
        pos.preparation.handoff.execute
        pos.print_jobs.read
        pos.print_jobs.execute
        pos.preparation.remakes.read
        pos.preparation.remakes.request
        pos.preparation.remakes.approve
        pos.preparation.remakes.execute
        pos.reporting.daily_close.read
        pos.reporting.daily_close.prepare
        pos.reporting.daily_close.finalize
        pos.inventory.read
        pos.inventory.record
        pos.inventory.manage
        pos.inventory.approve
        pos.inventory.cost.read
        pos.customers.read
        pos.customers.register
        pos.customers.associate
        pos.customers.service
        pos.customers.manage
        pos.loyalty.read
        pos.loyalty.redeem
        pos.loyalty.adjust.request
        pos.loyalty.adjust.approve
        workforce.staff.read
        workforce.staff.manage
        reports.view
        reports.export
      ].freeze

      # Retained operational contexts still express a few business guards through the
      # historical `owner` authority kind. In the target model that semantic authority
      # comes from the explicit Permission Profile grant, never from the account's
      # Manager/Staff classification.
      OWNER_SEMANTIC_CAPABILITIES = %w[
        pos.orders.cancel.approve
        pos.orders.exceptions.close
        pos.payments.reconciliation.approve
        pos.payments.review.read
        pos.payments.refund.approve
        pos.payments.refund.execute
        pos.cash.sessions.close
        pos.cash.sessions.force_close
        pos.cash.discrepancies.dispose
        pos.cash.movements.authorize
        pos.preparation.remakes.approve
        pos.reporting.daily_close.read
        pos.reporting.daily_close.prepare
        pos.reporting.daily_close.finalize
        pos.inventory.approve
        pos.customers.manage
        pos.loyalty.adjust.approve
      ].freeze

      REPORT_CATEGORIES = %w[
        sales cashier_shift preparation staff inventory_cost all
      ].freeze
      PERIOD_SCOPES = %w[daily monthly custom].freeze
      BRANCH_SCOPES = %w[current_branch assigned_branches all_brand_branches].freeze

      module_function

      def capability?(value)
        OPERATIONAL_CAPABILITIES.include?(value)
      end

      def grouped
        OPERATIONAL_CAPABILITIES.group_by { |code| code.split(".").first(2).join(".") }.freeze
      end

      def legacy_authority_kind(value)
        OWNER_SEMANTIC_CAPABILITIES.include?(value) ? :owner : :staff
      end
    end
  end
end
