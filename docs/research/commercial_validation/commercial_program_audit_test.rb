# frozen_string_literal: true

require "csv"
require "fileutils"
require "minitest/autorun"
require "pathname"
require "tmpdir"
require_relative "commercial_program_audit"

module Model
  include AfterFour::CommercialValidation
end

class CommercialProgramAuditTest < Minitest::Test
  ROOT = Pathname(__dir__).join("../../..").expand_path

  def test_canonical_program_has_exact_fail_closed_inventory
    result = Model::CommercialProgramAudit.new(root: ROOT).call

    assert_equal 28, result.metrics.fetch(:products)
    assert_equal 52, result.metrics.fetch(:combinations)
    assert_equal 48, result.metrics.fetch(:make_combinations)
    assert_equal 4, result.metrics.fetch(:buy_combinations)
    assert_equal 0, result.metrics.fetch(:verified_costs)
    assert_equal 0, result.metrics.fetch(:calculable_costs)
    assert_equal 77, result.metrics.fetch(:evidence_inventory_items)
    assert_equal 0, result.metrics.fetch(:evidence_intake_items)
    assert_equal 32, result.metrics.fetch(:atomic_gaps)
    assert_equal 75, result.metrics.fetch(:ce03_ballots)
    assert result.metrics.frozen?
    assert result.artifact_digests.frozen?
  end

  def test_rejects_cross_artifact_sourcing_mismatch
    with_program_copy do |root|
      mutate_csv(root, :readiness) do |table|
        table.first["buy_make"] = "BUY_FINISHED"
      end

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "readiness sourcing mismatch"
    end
  end

  def test_rejects_unsupported_result_while_evidence_is_missing
    with_program_copy do |root|
      mutate_csv(root, :costing) do |table|
        table.first["unit_cost_result_vnd"] = "12345"
      end

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "unit_cost_result_vnd must remain blank"
    end
  end

  def test_rejects_duplicate_evidence_identity
    with_program_copy do |root|
      mutate_csv(root, :evidence_inventory) do |table|
        table[1]["evidence_id"] = table[0]["evidence_id"]
      end

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "duplicate evidence ID"
    end
  end

  def test_rejects_authorized_ballot_without_a_recorded_owner_outcome
    with_program_copy do |root|
      path = root.join(Model::CommercialProgramAudit::FILES.fetch(:ce03))
      text = path.read.sub(
        "| `CE03-PKG-01R` | Packaging acquisition evidence recording | Gap 30 / documentation governance | `NOT_AUTHORIZED` / `PENDING_OWNER_DECISION` |",
        "| `CE03-PKG-01R` | Packaging acquisition evidence recording | Gap 30 / documentation governance | `AUTHORIZED` / `APPROVED` |"
      )
      path.write(text)

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "every ballot must remain unauthorized and pending"
    end
  end

  private

  def with_program_copy
    Dir.mktmpdir("commercial-program-audit") do |directory|
      root = Pathname(directory)
      Model::CommercialProgramAudit::FILES.each_value do |relative|
        destination = root.join(relative)
        FileUtils.mkdir_p(destination.dirname)
        FileUtils.cp(ROOT.join(relative), destination)
      end
      yield root
    end
  end

  def mutate_csv(root, key)
    path = root.join(Model::CommercialProgramAudit::FILES.fetch(key))
    table = CSV.read(path, headers: true)
    yield table
    CSV.open(path, "w", write_headers: true, headers: table.headers) do |csv|
      table.each { |row| csv << row }
    end
  end
end
