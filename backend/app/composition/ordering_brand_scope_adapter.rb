class OrderingBrandScopeAdapter
  include Orders::Application::Ports::BranchBrandResolver

  Port = Orders::Application::Ports::BranchBrandResolver

  def initialize(
    query: BrandManagement::Application::Queries::ResolveBranchAncestry.new(
      reader: BrandManagement::Infrastructure::Persistence::ActiveRecordBranchAncestryReader.new
    )
  )
    @query = query
  end

  def resolve(branch_id:)
    result = query.call(BrandManagement::Application::Contracts::BranchReference.new(branch_id))
    return Port::Result.found(result.ancestry.brand_id.to_s) if result.resolved?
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
