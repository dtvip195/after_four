module OrderCancellationComposition
  module_function

  def service
    Orders::Application::UseCases::ManageOrderCancellation.new(
      repository: Orders::Infrastructure::Persistence::ActiveRecordCancellationCaseRepository.new,
      financial_reader: CancellationFinancialSnapshotAdapter.new,
      preparation_gateway: CancellationPreparationGatewayAdapter.new,
      cancellation_transition_boundary:
        Orders::Infrastructure::Persistence::PostgresqlCancellationTransitionBoundary.new,
      unit_of_work: Orders::Infrastructure::Persistence::ActiveRecordOperationalUnitOfWork.new
    )
  end
end
