class CatalogRuntimeMutationBoundaryAdapter
  include Catalog::Application::Ports::RuntimeMutationBoundary

  def initialize(boundary: Catalog::Infrastructure::Persistence::PostgresqlRuntimeMutationBoundary.new)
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
