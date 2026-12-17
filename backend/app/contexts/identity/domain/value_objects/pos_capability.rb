module Identity
  module Domain
    module ValueObjects
      class PosCapability
        attr_reader :value

        def self.resolve(value)
          return unless value.instance_of?(String)

          BY_VALUE[value]
        end

        def self.all
          ALL
        end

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

        CATALOG_MENU_READ = new("pos.catalog.menu.read")
        CATALOG_AVAILABILITY_READ = new("pos.catalog.availability.read")
        CATALOG_AVAILABILITY_MANAGE = new("pos.catalog.availability.manage")
        ORDERS_READ = new("pos.orders.read")
        ORDERS_HISTORY_READ = new("pos.orders.history.read")
        ORDERS_CREATE = new("pos.orders.create")
        ORDERS_UPDATE = new("pos.orders.update")
        ORDERS_CONFIRM = new("pos.orders.confirm")
        ORDERS_HOLD = new("pos.orders.hold")
        ORDERS_EXCEPTIONS_READ = new("pos.orders.exceptions.read")
        ORDERS_CANCEL = new("pos.orders.cancel")
        ORDERS_CANCEL_APPROVE = new("pos.orders.cancel.approve")
        ORDERS_EXCEPTIONS_CLOSE = new("pos.orders.exceptions.close")
        PAYMENTS_READ = new("pos.payments.read")
        PAYMENTS_CASH_CONFIRM = new("pos.payments.cash.confirm")
        PAYMENTS_EVIDENCE_SUBMIT = new("pos.payments.evidence.submit")
        PAYMENTS_BANK_OBSERVE = new("pos.payments.bank.observe")
        PAYMENTS_REVIEW_READ = new("pos.payments.review.read")
        PAYMENTS_RECONCILIATION_APPROVE = new("pos.payments.reconciliation.approve")
        PAYMENTS_REFUND_REQUEST = new("pos.payments.refund.request")
        PAYMENTS_REFUND_APPROVE = new("pos.payments.refund.approve")
        PAYMENTS_REFUND_EXECUTE = new("pos.payments.refund.execute")
        CASH_SESSIONS_READ = new("pos.cash.sessions.read")
        CASH_SESSIONS_OPEN = new("pos.cash.sessions.open")
        CASH_SESSIONS_COUNT = new("pos.cash.sessions.count")
        CASH_SESSIONS_HANDOVER = new("pos.cash.sessions.handover")
        CASH_SESSIONS_CLOSE = new("pos.cash.sessions.close")
        CASH_SESSIONS_FORCE_CLOSE = new("pos.cash.sessions.force_close")
        CASH_DISCREPANCIES_DISPOSE = new("pos.cash.discrepancies.dispose")
        CASH_MOVEMENTS_AUTHORIZE = new("pos.cash.movements.authorize")
        CASH_MOVEMENTS_EXECUTE = new("pos.cash.movements.execute")
        PREPARATION_DISPATCH_READ = new("pos.preparation.dispatch.read")
        PREPARATION_DISPATCH_RECOVER = new("pos.preparation.dispatch.recover")
        PREPARATION_DISPATCH_RETRY = new("pos.preparation.dispatch.retry")
        PREPARATION_WORK_READ = new("pos.preparation.work.read")
        PREPARATION_WORK_EXECUTE = new("pos.preparation.work.execute")
        PREPARATION_HANDOFF_READ = new("pos.preparation.handoff.read")
        PREPARATION_HANDOFF_EXECUTE = new("pos.preparation.handoff.execute")
        PRINT_JOBS_READ = new("pos.print_jobs.read")
        PRINT_JOBS_EXECUTE = new("pos.print_jobs.execute")
        PREPARATION_REMAKES_READ = new("pos.preparation.remakes.read")
        PREPARATION_REMAKES_REQUEST = new("pos.preparation.remakes.request")
        PREPARATION_REMAKES_APPROVE = new("pos.preparation.remakes.approve")
        PREPARATION_REMAKES_EXECUTE = new("pos.preparation.remakes.execute")
        REPORTING_DAILY_CLOSE_READ = new("pos.reporting.daily_close.read")
        REPORTING_DAILY_CLOSE_PREPARE = new("pos.reporting.daily_close.prepare")
        REPORTING_DAILY_CLOSE_FINALIZE = new("pos.reporting.daily_close.finalize")
        INVENTORY_READ = new("pos.inventory.read")
        INVENTORY_RECORD = new("pos.inventory.record")
        INVENTORY_MANAGE = new("pos.inventory.manage")
        INVENTORY_APPROVE = new("pos.inventory.approve")
        INVENTORY_COST_READ = new("pos.inventory.cost.read")
        CUSTOMERS_READ = new("pos.customers.read")
        CUSTOMERS_REGISTER = new("pos.customers.register")
        CUSTOMERS_ASSOCIATE = new("pos.customers.associate")
        CUSTOMERS_SERVICE = new("pos.customers.service")
        CUSTOMERS_MANAGE = new("pos.customers.manage")
        LOYALTY_READ = new("pos.loyalty.read")
        LOYALTY_REDEEM = new("pos.loyalty.redeem")
        LOYALTY_ADJUST_REQUEST = new("pos.loyalty.adjust.request")
        LOYALTY_ADJUST_APPROVE = new("pos.loyalty.adjust.approve")

        ALL = [
          CATALOG_MENU_READ,
          CATALOG_AVAILABILITY_READ,
          CATALOG_AVAILABILITY_MANAGE,
          ORDERS_READ,
          ORDERS_HISTORY_READ,
          ORDERS_CREATE,
          ORDERS_UPDATE,
          ORDERS_CONFIRM,
          ORDERS_HOLD,
          ORDERS_EXCEPTIONS_READ,
          ORDERS_CANCEL,
          ORDERS_CANCEL_APPROVE,
          ORDERS_EXCEPTIONS_CLOSE,
          PAYMENTS_READ,
          PAYMENTS_CASH_CONFIRM,
          PAYMENTS_EVIDENCE_SUBMIT,
          PAYMENTS_BANK_OBSERVE,
          PAYMENTS_REVIEW_READ,
          PAYMENTS_RECONCILIATION_APPROVE,
          PAYMENTS_REFUND_REQUEST,
          PAYMENTS_REFUND_APPROVE,
          PAYMENTS_REFUND_EXECUTE,
          CASH_SESSIONS_READ,
          CASH_SESSIONS_OPEN,
          CASH_SESSIONS_COUNT,
          CASH_SESSIONS_HANDOVER,
          CASH_SESSIONS_CLOSE,
          CASH_SESSIONS_FORCE_CLOSE,
          CASH_DISCREPANCIES_DISPOSE,
          CASH_MOVEMENTS_AUTHORIZE,
          CASH_MOVEMENTS_EXECUTE,
          PREPARATION_DISPATCH_READ,
          PREPARATION_DISPATCH_RECOVER,
          PREPARATION_DISPATCH_RETRY,
          PREPARATION_WORK_READ,
          PREPARATION_WORK_EXECUTE,
          PREPARATION_HANDOFF_READ,
          PREPARATION_HANDOFF_EXECUTE,
          PRINT_JOBS_READ,
          PRINT_JOBS_EXECUTE,
          PREPARATION_REMAKES_READ,
          PREPARATION_REMAKES_REQUEST,
          PREPARATION_REMAKES_APPROVE,
          PREPARATION_REMAKES_EXECUTE,
          REPORTING_DAILY_CLOSE_READ,
          REPORTING_DAILY_CLOSE_PREPARE,
          REPORTING_DAILY_CLOSE_FINALIZE,
          INVENTORY_READ,
          INVENTORY_RECORD,
          INVENTORY_MANAGE,
          INVENTORY_APPROVE,
          INVENTORY_COST_READ,
          CUSTOMERS_READ,
          CUSTOMERS_REGISTER,
          CUSTOMERS_ASSOCIATE,
          CUSTOMERS_SERVICE,
          CUSTOMERS_MANAGE,
          LOYALTY_READ,
          LOYALTY_REDEEM,
          LOYALTY_ADJUST_REQUEST,
          LOYALTY_ADJUST_APPROVE
        ].freeze

        BY_VALUE = ALL.to_h { |capability| [ capability.value, capability ] }.freeze

        private_class_method :new, :allocate
      end
    end
  end
end
