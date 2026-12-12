class RemakeCaseGatewayAdapter
  Snapshot = Preparation::Application::Ports::RemakeCaseGateway::Snapshot

  def find(organization_id:, branch_id:, order_id:, case_id:)
    record = Orders::Infrastructure::Persistence::OrderCancellationCaseRecord.find_by(
      id: case_id,
      organization_id: organization_id,
      branch_id: branch_id,
      order_id: order_id
    )
    record && Snapshot.new(id: record.id.to_s, order_id: record.order_id.to_s, status: record.status)
  end
end
