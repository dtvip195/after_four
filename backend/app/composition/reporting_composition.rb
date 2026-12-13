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
end
