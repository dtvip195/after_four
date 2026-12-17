class OrderingInternalOrderReadScopeAdapter
  def call(branch_id:)
    Orders::Application::Contracts::OrderReadScope.__send__(
      :issue,
      mode: :all,
      branch_id:
    )
  rescue ArgumentError, TypeError
    raise Orders::Domain::Errors::RuleViolation.new(
      "invalid_branch_reference",
      "Internal Order read scope requires an exact Branch"
    )
  end
end
