class OrderingProvidedOrderReadScopeAdapter
  def initialize(read_scope:)
    unless Orders::Application::Contracts::OrderReadScope.trusted?(read_scope)
      raise ArgumentError, "trusted Order read scope is required"
    end

    @read_scope = read_scope
  end

  def call(branch_id:)
    unless read_scope.branch_id == branch_id.to_s.downcase
      raise ArgumentError, "Order read scope Branch does not match"
    end

    read_scope
  end

  private

  attr_reader :read_scope
end
