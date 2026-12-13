module InventoryComposition
  module_function

  def repository
    Inventory::Infrastructure::Persistence::ActiveRecordRepository.new
  end

  def operations(clock: -> { Time.current })
    Inventory::Application::UseCases::InventoryOperations.new(
      repository: repository,
      sales_cost_projection: InventorySalesCostProjectionAdapter.new(
        order_read_model: Orders::Infrastructure::Persistence::ActiveRecordOrderReadModel.new,
        payment_status_reader: Payments::Infrastructure::Persistence::ActiveRecordPaymentStatusReader.new,
        refund_read_model: Payments::Infrastructure::Persistence::ActiveRecordManagementRefundReadModel.new
      ),
      clock: clock,
      id_generator: -> { SecureRandom.uuid }
    )
  end
end
