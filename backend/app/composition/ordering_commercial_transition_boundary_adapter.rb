class OrderingCommercialTransitionBoundaryAdapter
  include Orders::Application::Ports::CommercialTransitionBoundary

  def initialize(
    boundary: Orders::Infrastructure::Persistence::PostgresqlCommercialTransitionBoundary.new
  )
    @boundary = boundary
  end

  def open(transaction:, **arguments)
    boundary.open(connection: transaction.connection, **arguments)
  end

  def evidence(transaction:, **arguments)
    boundary.evidence(connection: transaction.connection, **arguments)
  end

  def complete(transaction:, **arguments)
    boundary.complete(connection: transaction.connection, **arguments)
  end

  private

  attr_reader :boundary
end
