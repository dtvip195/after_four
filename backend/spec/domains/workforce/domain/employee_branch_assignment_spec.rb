require "spec_helper"
require File.expand_path("../../../../app/contexts/workforce/domain/value_objects/employee_id", __dir__)
require File.expand_path("../../../../app/contexts/workforce/domain/value_objects/organization_reference", __dir__)
require File.expand_path("../../../../app/contexts/workforce/domain/value_objects/employee_branch_assignment_id", __dir__)
require File.expand_path("../../../../app/contexts/workforce/domain/value_objects/branch_reference", __dir__)
require File.expand_path("../../../../app/contexts/workforce/domain/value_objects/brand_reference", __dir__)
require File.expand_path("../../../../app/contexts/workforce/domain/value_objects/owner_approval_reference", __dir__)
require File.expand_path("../../../../app/contexts/workforce/domain/value_objects/approving_actor_reference", __dir__)
require File.expand_path("../../../../app/contexts/workforce/domain/aggregates/employee_branch_assignment", __dir__)

RSpec.describe Workforce::Domain::Aggregates::EmployeeBranchAssignment do
  let(:values) { Workforce::Domain::ValueObjects }
  let(:now) { Time.utc(2026, 11, 28, 0, 0, 0) }

  def uuid(number)
    format("00000000-0000-0000-0000-%012d", number)
  end

  def attributes(overrides = {})
    values = Workforce::Domain::ValueObjects
    {
      id: values::EmployeeBranchAssignmentId.new(uuid(1)),
      organization_reference: values::OrganizationReference.new(uuid(2)),
      brand_reference: values::BrandReference.new(uuid(3)),
      employee_id: values::EmployeeId.new(uuid(4)),
      branch_reference: values::BranchReference.new(uuid(5)),
      assignment_kind: :primary,
      effective_from: now,
      effective_until: nil,
      terminated_at: nil,
      reason: "Owner-approved assignment",
      owner_approval_reference: values::OwnerApprovalReference.new(uuid(6)),
      approved_by_actor_reference: values::ApprovingActorReference.new(uuid(7)),
      termination_approval_reference: nil,
      ended_by_actor_reference: nil,
      supersession_generation: 0,
      superseded_by_assignment_id: nil,
      superseded_at: nil,
      lock_version: 0,
      created_at: now,
      updated_at: now
    }.merge(overrides)
  end

  it "uses distinct immutable nonzero UUID value objects for D6" do
    owner = values::OwnerApprovalReference.new(uuid(10))
    actor = values::ApprovingActorReference.new(uuid(10))

    expect(owner).not_to eq(actor)
    expect(owner).to be_frozen
    expect(actor).to be_frozen
    expect { values::OwnerApprovalReference.new("00000000-0000-0000-0000-000000000000") }
      .to raise_error(ArgumentError)
    expect { values::ApprovingActorReference.new("aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa".upcase) }
      .to raise_error(ArgumentError)
  end

  it "enforces the 90 consecutive 24-hour temporary maximum" do
    exact = described_class.reconstitute(**attributes(
      assignment_kind: :temporary,
      effective_until: now + (90 * 24 * 60 * 60)
    ))

    expect(exact).to be_frozen
    expect do
      described_class.reconstitute(**attributes(
        assignment_kind: :temporary,
        effective_until: now + (90 * 24 * 60 * 60) + 1
      ))
    end.to raise_error(ArgumentError, /90 consecutive/)
  end

  it "uses half-open effective intervals and excludes superseded facts" do
    assignment = described_class.reconstitute(**attributes(effective_until: now + 60))

    expect(assignment).to be_primary
    expect(assignment.effective_at?(as_of: now)).to be(true)
    expect(assignment.effective_at?(as_of: now + 59)).to be(true)
    expect(assignment.effective_at?(as_of: now + 60)).to be(false)

    superseded = described_class.reconstitute(**attributes(
      superseded_by_assignment_id: values::EmployeeBranchAssignmentId.new(uuid(11)),
      superseded_at: now + 30,
      updated_at: now + 30,
      lock_version: 1
    ))
    expect(superseded.effective_at?(as_of: now)).to be(false)
  end

  it "requires complete termination evidence and preserves creation provenance" do
    expect do
      described_class.reconstitute(**attributes(terminated_at: now + 10, updated_at: now + 10))
    end.to raise_error(ArgumentError, /termination evidence/)

    terminated = described_class.reconstitute(**attributes(
      terminated_at: now + 10,
      termination_approval_reference: values::OwnerApprovalReference.new(uuid(12)),
      ended_by_actor_reference: values::ApprovingActorReference.new(uuid(13)),
      lock_version: 1,
      updated_at: now + 10
    ))
    expect(terminated.effective_at?(as_of: now + 10)).to be(false)
    expect(terminated.owner_approval_reference.to_s).to eq(uuid(6))
  end

  it "rejects incomplete supersession, self-links, non-UTC time and invalid generations" do
    expect do
      described_class.reconstitute(**attributes(
        superseded_by_assignment_id: values::EmployeeBranchAssignmentId.new(uuid(11))
      ))
    end.to raise_error(ArgumentError, /supersession evidence/)

    expect do
      described_class.reconstitute(**attributes(
        superseded_by_assignment_id: values::EmployeeBranchAssignmentId.new(uuid(1)),
        superseded_at: now,
        updated_at: now
      ))
    end.to raise_error(ArgumentError, /itself/)

    expect do
      described_class.reconstitute(**attributes(effective_from: Time.new(2026, 11, 28, 0, 0, 0, "+07:00")))
    end.to raise_error(ArgumentError, /UTC/)

    expect do
      described_class.reconstitute(**attributes(supersession_generation: 2_147_483_648))
    end.to raise_error(ArgumentError)
  end
end
