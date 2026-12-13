module RemakeComposition
  module_function

  def service
    Preparation::Application::UseCases::ManageRemake.new(
      repository: Preparation::Infrastructure::Persistence::ActiveRecordRemakeRepository.new(
        audit_log: Preparation::Infrastructure::Adapters::ActiveRecordAuditLog.new
      ),
      case_gateway: RemakeCaseGatewayAdapter.new
    )
  end
end
