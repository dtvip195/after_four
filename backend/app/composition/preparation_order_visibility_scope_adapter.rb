class PreparationOrderVisibilityScopeAdapter
  def call(read_scope:)
    unless Orders::Application::Contracts::OrderReadScope.trusted?(read_scope)
      raise ArgumentError, "trusted Order read scope is required"
    end

    Preparation::Application::Contracts::OrderVisibilityScope.new(
      mode: read_scope.mode,
      branch_id: read_scope.branch_id,
      starts_at: read_scope.starts_at,
      ends_at: read_scope.ends_at
    )
  end
end
