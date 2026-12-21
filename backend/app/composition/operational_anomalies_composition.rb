# Composition root for the bounded operational anomaly read model.
module OperationalAnomaliesComposition
  module_function

  def query(brand_id:, branch_id:, window_days:, include_cash:)
    Operations::Application::Queries::ReadOperationalAnomalies.new(
      reader: OperationalAnomaliesReadAdapter.new
    ).call(
      brand_id:,
      branch_id:,
      window_days:,
      include_cash:
    )
  end
end
