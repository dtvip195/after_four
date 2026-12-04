class OrderingOrganizationScopeAdapter
  include Orders::Application::Ports::BranchOrganizationResolver

  Port = Orders::Application::Ports::BranchOrganizationResolver

  def initialize(
    query: Organization::Application::Queries::ResolveBranchAncestry.new(
      reader: Organization::Infrastructure::Persistence::ActiveRecordBranchAncestryReader.new
    )
  )
    @query = query
  end

  def resolve(branch_id:)
    result = query.call(Organization::Application::Contracts::BranchReference.new(branch_id))
    return Port::Result.found(result.ancestry.organization_id.to_s) if result.resolved?
    return Port::Result.not_found if result.not_found? || result.invalid?
    return Port::Result.inconsistent if result.inconsistent?
    if result.unavailable?
      return Port::Result.unavailable(
        Orders::Application::Contracts::SafeFailureReference.new(result.failure_reference.to_s)
      )
    end

    Port::Result.inconsistent
  rescue ArgumentError
    Port::Result.inconsistent
  end

  private

  attr_reader :query
end
