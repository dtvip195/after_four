require "rails_helper"

RSpec.describe "Workforce administration persistence" do
  let(:recorded_at) { Time.utc(2026, 12, 1, 10, 0, 0) }
  let(:organization) do
    Organization::Infrastructure::Persistence::OrganizationRecord.create!(name: "Administration Org")
  end
  let(:brand) do
    Organization::Infrastructure::Persistence::BrandRecord.create!(
      organization: organization,
      name: "Administration Brand"
    )
  end
  let(:branch) do
    Organization::Infrastructure::Persistence::BranchRecord.create!(
      brand: brand,
      name: "Administration Branch",
      timezone_name: "UTC"
    )
  end
  let(:employee_repository) do
    Workforce::Infrastructure::Persistence::ActiveRecordEmployeeRepository.new
  end
  let(:assignment_repository) do
    Workforce::Infrastructure::Persistence::ActiveRecordEmployeeBranchAssignmentRepository.new
  end
  let(:employee_id) { SecureRandom.uuid }

  it "creates an Employee idempotently only through sealed Organization authority" do
    use_case = Workforce::Application::UseCases::CreateEmployee.new(
      employee_repository: employee_repository
    )
    authorization = authorization(:employee_create, at: recorded_at)

    first = use_case.call(authorization: authorization, employee_id: employee_id)
    replay = use_case.call(authorization: authorization, employee_id: employee_id)

    expect(first.replayed).to be(false)
    expect(replay.replayed).to be(true)
    expect(replay.employee.id).to eq(first.employee.id)
    expect(Workforce::Infrastructure::Persistence::EmployeeRecord.count).to eq(1)
    expect do
      use_case.call(authorization: Object.new, employee_id: SecureRandom.uuid)
    end.to raise_error(Workforce::Application::Errors::UnauthorizedAdministration)
  end

  it "persists Owner-approved primary and bounded temporary assignments" do
    employee = create_employee
    create = create_assignment_use_case

    primary = create.call(
      **assignment_arguments(employee.id.to_s),
      authorization: authorization(:assignment_create, at: recorded_at),
      assignment_id: SecureRandom.uuid,
      assignment_kind: :primary,
      effective_until: recorded_at + 99.days
    ).assignment
    temporary = create.call(
      **assignment_arguments(employee.id.to_s, from: recorded_at + 100.days),
      authorization: authorization(:assignment_create, at: recorded_at + 1),
      assignment_id: SecureRandom.uuid,
      assignment_kind: :temporary,
      effective_until: recorded_at + 190.days
    ).assignment

    expect(primary).to be_primary
    expect(temporary).to be_temporary
    expect(temporary.effective_until - temporary.effective_from).to eq(90.days)
    expect do
      create.call(
        **assignment_arguments(employee.id.to_s, from: recorded_at + 200.days),
        authorization: authorization(:assignment_create, at: recorded_at + 2),
        assignment_id: SecureRandom.uuid,
        assignment_kind: :temporary,
        effective_until: recorded_at + 291.days
      )
    end.to raise_error(ArgumentError, /90 consecutive/)
  end

  it "terminates once with immutable Owner and actor evidence" do
    assignment = create_primary_assignment
    authorization = authorization(:assignment_terminate, at: recorded_at + 1.hour)
    use_case = Workforce::Application::UseCases::TerminateEmployeeBranchAssignment.new(
      assignment_repository: assignment_repository
    )

    result = use_case.call(authorization: authorization, assignment_id: assignment.id.to_s)
    persisted = Workforce::Infrastructure::Persistence::EmployeeBranchAssignmentMapper.new.to_domain(
      Workforce::Infrastructure::Persistence::EmployeeBranchAssignmentRecord.find(assignment.id.to_s)
    )

    expect(result.assignment).to be_terminated
    expect(persisted.termination_approval_reference).to eq(authorization.owner_approval_reference)
    expect(persisted.ended_by_actor_reference).to eq(authorization.approving_actor_reference)
    expect(persisted.lock_version).to eq(1)
    expect do
      use_case.call(
        authorization: authorization(:assignment_terminate, at: recorded_at + 2.hours),
        assignment_id: assignment.id.to_s
      )
    end.to raise_error(ArgumentError, /already closed/)
  end

  it "supersedes history atomically and preserves a complete generation lineage" do
    assignment = create_primary_assignment
    authorization = authorization(:assignment_supersede, at: recorded_at + 1.hour)
    successor_id = SecureRandom.uuid
    use_case = Workforce::Application::UseCases::SupersedeEmployeeBranchAssignment.new(
      assignment_repository: assignment_repository
    )

    result = use_case.call(
      authorization: authorization,
      assignment_id: assignment.id.to_s,
      successor_id: successor_id,
      brand_reference: brand.id,
      branch_reference: branch.id,
      assignment_kind: :primary,
      effective_from: recorded_at + 1.day,
      effective_until: nil,
      reason: "Owner-approved schedule correction"
    )

    expect(result.predecessor).to be_superseded
    expect(result.predecessor.superseded_by_assignment_id.to_s).to eq(successor_id)
    expect(result.successor.supersession_generation).to eq(1)
    mapper = Workforce::Infrastructure::Persistence::EmployeeBranchAssignmentMapper.new
    lineage = Workforce::Infrastructure::Persistence::EmployeeBranchAssignmentRecord
      .where(organization_id: organization.id, employee_id: employee_id)
      .order(:supersession_generation)
      .map { |record| mapper.to_domain(record) }
    expect(lineage.map(&:supersession_generation)).to eq([ 0, 1 ])
  end

  it "enforces unique approval use and rejects history truncation" do
    employee = create_employee
    shared = authorization(:assignment_create, at: recorded_at)
    create_assignment_use_case.call(
      **assignment_arguments(employee.id.to_s),
      authorization: shared,
      assignment_id: SecureRandom.uuid,
      assignment_kind: :temporary,
      effective_until: recorded_at + 1.hour
    )

    expect do
      create_assignment_use_case.call(
        **assignment_arguments(employee.id.to_s, from: recorded_at + 2.hours),
        authorization: shared,
        assignment_id: SecureRandom.uuid,
        assignment_kind: :temporary,
        effective_until: recorded_at + 3.hours
      )
    end.to raise_error(Workforce::Application::Ports::EmployeeBranchAssignmentRepository::DuplicateApprovalReference)
    expect do
      Workforce::Infrastructure::Persistence::EmployeeBranchAssignmentRecord.connection.execute(
        "TRUNCATE employee_branch_assignments"
      )
    end.to raise_error(ActiveRecord::StatementInvalid)
  end

  it "maps deferred schedule conflicts to the Workforce repository contract" do
    employee = create_employee
    create = create_assignment_use_case
    create.call(
      **assignment_arguments(employee.id.to_s),
      authorization: authorization(:assignment_create, at: recorded_at),
      assignment_id: SecureRandom.uuid,
      assignment_kind: :primary,
      effective_until: nil
    )

    expect do
      create.call(
        **assignment_arguments(employee.id.to_s),
        authorization: authorization(:assignment_create, at: recorded_at + 1),
        assignment_id: SecureRandom.uuid,
        assignment_kind: :primary,
        effective_until: nil
      )
    end.to raise_error(Workforce::Application::Ports::EmployeeBranchAssignmentRepository::ScheduleConflict)
  end

  def create_employee
    Workforce::Application::UseCases::CreateEmployee.new(employee_repository: employee_repository).call(
      authorization: authorization(:employee_create, at: recorded_at),
      employee_id: employee_id
    ).employee
  end

  def create_primary_assignment
    employee = create_employee
    create_assignment_use_case.call(
      **assignment_arguments(employee.id.to_s),
      authorization: authorization(:assignment_create, at: recorded_at),
      assignment_id: SecureRandom.uuid,
      assignment_kind: :primary,
      effective_until: nil
    ).assignment
  end

  def create_assignment_use_case
    Workforce::Application::UseCases::CreateEmployeeBranchAssignment.new(
      employee_repository: employee_repository,
      assignment_repository: assignment_repository
    )
  end

  def assignment_arguments(employee_reference, from: recorded_at)
    {
      brand_reference: brand.id,
      employee_id: employee_reference,
      branch_reference: branch.id,
      effective_from: from,
      reason: "Owner-approved Branch assignment"
    }
  end

  def authorization(operation, at:)
    Workforce::Application::Contracts::AdministrationAuthorization.__send__(
      :issue,
      operation: operation,
      organization_reference: Workforce::Domain::ValueObjects::OrganizationReference.new(organization.id),
      approving_actor_reference: Workforce::Domain::ValueObjects::ApprovingActorReference.new(SecureRandom.uuid),
      session_reference: SecureRandom.uuid,
      owner_approval_reference: Workforce::Domain::ValueObjects::OwnerApprovalReference.new(SecureRandom.uuid),
      assurance_reference: SecureRandom.uuid,
      role_assignment_reference: SecureRandom.uuid,
      authorized_at: at
    )
  end
end
