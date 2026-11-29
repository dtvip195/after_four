require "rails_helper"

RSpec.describe Identity::Infrastructure::Adapters::WorkforceEmployeeBranchScopeAdapter do
  Query = Struct.new(:result) do
    attr_reader :calls

    def call(**arguments)
      @calls ||= []
      @calls << arguments
      result
    end
  end

  let(:organization_id) { "11111111-1111-4111-8111-111111111111" }
  let(:employee_id) { "22222222-2222-4222-8222-222222222222" }
  let(:branch_id) { "33333333-3333-4333-8333-333333333333" }
  let(:assignment_id) { "44444444-4444-4444-8444-444444444444" }
  let(:evaluated_at) { Time.utc(2026, 11, 30, 1) }
  let(:query) { Query.new(workforce_result) }
  subject(:adapter) { described_class.new(workforce_query: query) }

  it "maps attributable effective Workforce evidence into the Identity port" do
    result = adapter.call(**arguments)

    expect(result).to be_effective
    expect(result.evidence.employee_id).to eq(employee_id)
    expect(result.evidence.organization_id.value).to eq(organization_id)
    expect(result.evidence.branch_id.value).to eq(branch_id)
    expect(result.evidence.assignment_reference.value).to eq(assignment_id)
    expect(query.calls.first).to include(evaluated_at: evaluated_at)
  end

  it "maps closed negative and dependency outcomes without granting authority" do
    query.result = Workforce::Application::Contracts::ResolveEffectiveEmployeeBranchAccessResult.not_effective
    expect(adapter.call(**arguments)).to be_not_effective

    query.result = Workforce::Application::Contracts::ResolveEffectiveEmployeeBranchAccessResult.inconsistent
    expect(adapter.call(**arguments)).to be_inconsistent

    query.result = Workforce::Application::Contracts::ResolveEffectiveEmployeeBranchAccessResult.unavailable(assignment_id)
    unavailable = adapter.call(**arguments)
    expect(unavailable).to be_unavailable
    expect(unavailable.failure_reference.value).to eq(assignment_id)
  end

  it "fails closed for mismatched effective evidence" do
    access = effective_access(branch: "55555555-5555-4555-8555-555555555555")
    query.result = Workforce::Application::Contracts::ResolveEffectiveEmployeeBranchAccessResult.effective(access)

    expect(adapter.call(**arguments)).to be_inconsistent
  end

  it "does not translate unexpected implementation defects into an availability result" do
    allow(query).to receive(:call).and_raise(NoMethodError)

    expect { adapter.call(**arguments) }
      .to raise_error(Identity::Application::Errors::UnexpectedFailure)
  end

  private

  def arguments
    {
      employee_id: employee_id,
      organization_id: organization_id,
      branch_id: branch_id,
      evaluated_at: evaluated_at
    }
  end

  def workforce_result
    Workforce::Application::Contracts::ResolveEffectiveEmployeeBranchAccessResult.effective(effective_access)
  end

  def effective_access(branch: branch_id)
    assignment = Workforce::Domain::Aggregates::EmployeeBranchAssignment.reconstitute(
      id: Workforce::Domain::ValueObjects::EmployeeBranchAssignmentId.new(assignment_id),
      organization_reference: Workforce::Domain::ValueObjects::OrganizationReference.new(organization_id),
      brand_reference: Workforce::Domain::ValueObjects::BrandReference.new("66666666-6666-4666-8666-666666666666"),
      employee_id: Workforce::Domain::ValueObjects::EmployeeId.new(employee_id),
      branch_reference: Workforce::Domain::ValueObjects::BranchReference.new(branch),
      assignment_kind: :primary,
      effective_from: evaluated_at - 60,
      effective_until: nil,
      terminated_at: nil,
      reason: "Assigned",
      owner_approval_reference: Workforce::Domain::ValueObjects::OwnerApprovalReference.new("77777777-7777-4777-8777-777777777777"),
      approved_by_actor_reference: Workforce::Domain::ValueObjects::ApprovingActorReference.new("88888888-8888-4888-8888-888888888888"),
      termination_approval_reference: nil,
      ended_by_actor_reference: nil,
      supersession_generation: 0,
      superseded_by_assignment_id: nil,
      superseded_at: nil,
      lock_version: 0,
      created_at: evaluated_at - 60,
      updated_at: evaluated_at - 60
    )
    Workforce::Application::Contracts::EffectiveEmployeeBranchAccess.build(
      assignment: assignment,
      evaluated_at: evaluated_at
    )
  end
end
