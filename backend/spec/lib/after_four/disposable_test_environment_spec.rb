require "spec_helper"
require_relative "../../../lib/after_four/disposable_test_environment"

RSpec.describe AfterFour::DisposableTestEnvironment do
  describe AfterFour::DisposableTestEnvironment::Evidence do
    subject(:evidence) do
      described_class.new(
        container_id: "container-1", invocation_id: "invocation-1", cluster_id: "cluster-1",
        database: "database-1", database_oid: "16384", database_owner: "owner-1",
        database_marker: "marker-1", host: "127.0.0.1", port: 45_321
      )
    end

    it "accepts the same container, cluster, endpoint, and database identity" do
      expect(evidence.verify!(evidence.with)).to be(true)
    end

    %i[container_id invocation_id cluster_id database database_oid database_owner database_marker host port].each do |field|
      it "refuses cleanup when #{field} changes" do
        observed = evidence.with(field => "replacement")
        expect { evidence.verify!(observed) }
          .to raise_error(AfterFour::DisposableTestEnvironment::OwnershipMismatch, /#{field}/)
      end
    end
  end

  describe AfterFour::DisposableTestEnvironment::ChildSupervisor do
    it "waits for the child and returns its failure status" do
      supervisor = described_class.new
      status = supervisor.run({}, [ RbConfig.ruby, "-e", "exit 17" ], chdir: Dir.pwd)
      expect(status.exitstatus).to eq(17)
    end

    it "terminates a child started after an interruption was already received" do
      supervisor = described_class.new
      supervisor.send(:interrupt, "INT")
      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      status = supervisor.run({}, [ RbConfig.ruby, "-e", "sleep 30" ], chdir: Dir.pwd)

      expect(status).to be_signaled
      expect(Process.clock_gettime(Process::CLOCK_MONOTONIC) - started).to be < 2
      expect(supervisor.received_signal).to eq("INT")
    end
  end
end
