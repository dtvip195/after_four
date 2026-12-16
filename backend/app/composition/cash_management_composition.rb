module CashManagementComposition
  module_function

  def service
    CashManagement::Application::UseCases::ManageCashSession.new(
      repository: repository,
      operating_day_resolver: method(:operating_day)
    )
  end

  def repository
    CashManagement::Infrastructure::Persistence::ActiveRecordCashSessionRepository.new(
      audit_log: CashManagement::Infrastructure::Adapters::ActiveRecordAuditLog.new
    )
  end

  def operating_day(brand_id:, branch_id:, at:)
    query = BrandManagement::Application::Queries::ReadOperationalContextDirectory.new(
      reader: BrandManagement::Infrastructure::Persistence::ActiveRecordOperationalContextDirectoryReader.new
    )
    result = query.call(
      brand_reference: BrandManagement::Application::Contracts::BrandReference.new(brand_id)
    )
    branch = result.directory&.brands&.flat_map(&:branches)&.find { |candidate| candidate.id == branch_id }
    unless result.found? && branch
      raise CashManagement::Domain::Errors::RuleViolation.new("resource_not_found", "Branch was not found")
    end

    at.in_time_zone(branch.timezone_name).to_date
  rescue BrandManagement::Application::Errors::UnexpectedFailure
    raise CashManagement::Domain::Errors::RuleViolation.new("service_unavailable", "Branch context is unavailable")
  end
end
