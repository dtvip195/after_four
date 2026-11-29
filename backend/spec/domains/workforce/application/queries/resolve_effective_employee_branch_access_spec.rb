require "spec_helper"
require File.expand_path("../../../../../app/contexts/workforce/domain/value_objects/employee_id", __dir__)
require File.expand_path("../../../../../app/contexts/workforce/domain/value_objects/organization_reference", __dir__)
require File.expand_path("../../../../../app/contexts/workforce/domain/value_objects/employee_branch_assignment_id", __dir__)
require File.expand_path("../../../../../app/contexts/workforce/domain/value_objects/branch_reference", __dir__)
require File.expand_path("../../../../../app/contexts/workforce/domain/value_objects/brand_reference", __dir__)
require File.expand_path("../../../../../app/contexts/workforce/domain/value_objects/owner_approval_reference", __dir__)
require File.expand_path("../../../../../app/contexts/workforce/domain/value_objects/approving_actor_reference", __dir__)
require File.expand_path("../../../../../app/contexts/workforce/domain/aggregates/employee_branch_assignment", __dir__)
require File.expand_path("../../../../../app/contexts/workforce/application/contracts/effective_employee_branch_access", __dir__)
require File.expand_path("../../../../../app/contexts/workforce/application/contracts/resolve_effective_employee_branch_access_result", __dir__)
require File.expand_path("../../../../../app/contexts/workforce/application/ports/employee_branch_assignment_reader", __dir__)
require File.expand_path("../../../../../app/contexts/workforce/application/queries/resolve_effective_employee_branch_access", __dir__)

RSpec.describe Workforce::Application::Queries::ResolveEffectiveEmployeeBranchAccess do
  Reader = Workforce::Application::Ports::EmployeeBranchAssignmentReader

  let(:values) { Workforce::Domain::ValueObjects }
  let(:now) { Time.utc(2026, 11, 28, 0, 0, 0) }
  let(:organization) { values::OrganizationReference.new(uuid(1)) }
  let(:employee) { values::EmployeeId.new(uuid(2)) }
  let(:branch) { values::BranchReference.new(uuid(3)) }

  def uuid(number)
    format("00000000-0000-0000-0000-%012d", number)
  end

  def assignment(id:, generation: 0, branch: self.branch, successor: nil, start: now, finish: nil)
    values = Workforce::Domain::ValueObjects
    Workforce::Domain::Aggregates::EmployeeBranchAssignment.reconstitute(
      id: values::EmployeeBranchAssignmentId.new(uuid(id)),
      organization_reference: organization,
      brand_reference: values::BrandReference.new(uuid(4)),
      employee_id: employee,
      branch_reference: branch,
      assignment_kind: :primary,
      effective_from: start,
      effective_until: finish,
      terminated_at: nil,
      reason: "Attributable test fact",
      owner_approval_reference: values::OwnerApprovalReference.new(uuid(5)),
      approved_by_actor_reference: values::ApprovingActorReference.new(uuid(6)),
      termination_approval_reference: nil,
      ended_by_actor_reference: nil,
      supersession_generation: generation,
      superseded_by_assignment_id: successor && values::EmployeeBranchAssignmentId.new(uuid(successor)),
      superseded_at: successor && now,
      lock_version: successor ? 1 : 0,
      created_at: now,
      updated_at: now
    )
  end

  def reader_returning(rows)
    Class.new do
      define_method(:initialize) { |result| @result = result }
      define_method(:read_complete_lineage) { |**| @result }
    end.new(rows)
  end

  def call(reader, overrides = {})
    described_class.new(reader: reader).call(**{
      organization_reference: organization,
      employee_id: employee,
      branch_reference: branch,
      evaluated_at: now
    }.merge(overrides))
  end

  it "returns invalid without reading for a wrong semantic type" do
    reader = instance_double("Reader")
    result = call(reader, branch_reference: employee)

    expect(result).to be_invalid
  end

  it "returns not_effective for a complete empty snapshot" do
    expect(call(reader_returning([]))).to be_not_effective
  end

  it "returns an immutable eligibility projection for exactly one current leaf" do
    result = call(reader_returning([ assignment(id: 10) ]))

    expect(result).to be_effective
    expect(result.access.assignment_id.to_s).to eq(uuid(10))
    expect(result.access).to be_frozen
  end

  it "validates a complete cross-branch lineage before filtering the requested branch" do
    other_branch = values::BranchReference.new(uuid(30))
    predecessor = assignment(id: 10, successor: 11)
    successor = assignment(id: 11, generation: 1, branch: other_branch)

    expect(call(reader_returning([ predecessor, successor ]))).to be_not_effective
  end

  it "rejects missing successors, duplicate predecessors, generation gaps and cycles" do
    missing = [ assignment(id: 10, successor: 99) ]
    expect(call(reader_returning(missing))).to be_inconsistent

    duplicate = [
      assignment(id: 10, successor: 12),
      assignment(id: 11, successor: 12),
      assignment(id: 12, generation: 1)
    ]
    expect(call(reader_returning(duplicate))).to be_inconsistent

    gap = [ assignment(id: 10, successor: 11), assignment(id: 11, generation: 2) ]
    expect(call(reader_returning(gap))).to be_inconsistent

    cycle = [ assignment(id: 10, generation: 1, successor: 11), assignment(id: 11, generation: 2, successor: 10) ]
    expect(call(reader_returning(cycle))).to be_inconsistent
  end

  it "maps typed incomplete and invalid persisted failures without hiding programming defects" do
    unavailable_reader = Class.new do
      def read_complete_lineage(**)
        raise Reader::IncompleteRead.new(reference: "safe-reference")
      end
    end.new
    expect(call(unavailable_reader)).to be_unavailable

    inconsistent_reader = Class.new do
      def read_complete_lineage(**)
        raise Reader::InvalidPersistedGraph
      end
    end.new
    expect(call(inconsistent_reader)).to be_inconsistent

    programming_reader = Class.new do
      def read_complete_lineage(**)
        raise NoMethodError, "programming defect"
      end
    end.new
    expect { call(programming_reader) }.to raise_error(NoMethodError)
  end
end
