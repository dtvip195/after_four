module MobileCommandRecoveryComposition
  module_function

  def reconcile_use_case
    Platform::MobileCommandRecovery::Application::UseCases::ReconcileMobileCommands.new(
      lookups: {
        orders: Orders::Infrastructure::Persistence::ActiveRecordMobileCommandLookup.new,
        payments: Payments::Infrastructure::Persistence::ActiveRecordMobileCommandLookup.new,
        cash_management: CashManagement::Infrastructure::Persistence::ActiveRecordMobileCommandLookup.new,
        preparation: Preparation::Infrastructure::Persistence::ActiveRecordMobileCommandLookup.new,
        catalog: Catalog::Infrastructure::Persistence::ActiveRecordMobileCommandLookup.new,
        customers: Customers::Infrastructure::Persistence::ActiveRecordMobileCommandLookup.new,
        operations: Operations::Infrastructure::Persistence::ActiveRecordMobileCommandLookup.new
      }
    )
  end
end
