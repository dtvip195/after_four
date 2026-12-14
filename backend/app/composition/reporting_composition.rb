module ReportingComposition
  module_function

  def service(clock: -> { Time.current })
    Reporting::Application::UseCases::ManageDailyClosing.new(
      repository: Reporting::Infrastructure::Persistence::ActiveRecordDailyClosingRepository.new(
        audit_log: Reporting::Infrastructure::Adapters::ActiveRecordAuditLog.new
      ),
      source_projection: DailyClosingSourceProjectionAdapter.new,
      boundary_configuration:
        Reporting::Infrastructure::Adapters::EnvironmentDailyClosingBoundaryConfiguration.new,
      clock: clock
    )
  end

  def growth_overview
    Reporting::Application::UseCases::GetGrowthOverview.new(
      projection: Reporting::Infrastructure::Persistence::ActiveRecordGrowthOverviewProjection.new(
        order_metrics_query: Orders::Application::Queries::ReadGrowthMetrics.new(
          reader: Orders::Infrastructure::Persistence::ActiveRecordGrowthMetricsReadModel.new
        ),
        payment_metrics_query: Payments::Application::Queries::ReadGrowthMetrics.new(
          reader: Payments::Infrastructure::Persistence::ActiveRecordGrowthMetricsReadModel.new
        ),
        customer_metrics_query: Customers::Application::Queries::ReadGrowthMetrics.new(
          reader: Customers::Infrastructure::Persistence::ActiveRecordGrowthMetricsReadModel.new
        ),
        loyalty_metrics_query: Loyalty::Application::Queries::ReadGrowthMetrics.new(
          reader: Loyalty::Infrastructure::Persistence::ActiveRecordGrowthMetricsReadModel.new
        )
      )
    )
  end
end
