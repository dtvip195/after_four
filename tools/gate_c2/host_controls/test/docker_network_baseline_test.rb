# frozen_string_literal: true

require_relative "test_helper"

class DockerNetworkBaselineTest < Minitest::Test
  def baseline(networks:)
    {
      "schema_version" => "after-four-docker-network-baseline-v1",
      "daemon" => {
        "server_version" => "29.8.0", "operating_system" => "Docker Desktop",
        "docker_root_dir_sha256" => "c" * 64
      },
      "networks" => networks
    }
  end

  def bridge(gateway: "172.17.0.1")
    {
      "id" => "a" * 64, "name" => "bridge", "driver" => "bridge", "scope" => "local",
      "internal" => false, "attachable" => false, "ingress" => false,
      "created" => "2026-11-30T00:00:00Z", "config_only" => false, "config_from" => {},
      "options" => {}, "labels" => {}, "ipam" => { "driver" => "default", "config" => [{ "gateway" => gateway }] },
      "containers" => {}
    }
  end

  def test_accepts_identical_pre_and_post_state
    value = baseline(networks: [bridge])
    result = AfterFour::GateC2::HostControls::DockerNetworkBaseline.verify!(before: value, after: value)
    assert_equal "PASS", result.fetch("status")
    assert_equal [], result.fetch("unexpected_changes")
  end

  def test_fails_closed_for_added_removed_or_changed_network
    changed = baseline(networks: [bridge(gateway: "172.18.0.1")])
    error = assert_raises(AfterFour::GateC2::HostControls::Failure) do
      AfterFour::GateC2::HostControls::DockerNetworkBaseline.verify!(
        before: baseline(networks: [bridge]), after: changed
      )
    end
    assert_equal "DOCKER_NETWORK_BASELINE_CHANGED", error.code

    added = baseline(networks: [bridge, bridge.merge("id" => "b" * 64, "name" => "unexpected")])
    assert_raises(AfterFour::GateC2::HostControls::Failure) do
      AfterFour::GateC2::HostControls::DockerNetworkBaseline.verify!(
        before: baseline(networks: [bridge]), after: added
      )
    end

    assert_raises(AfterFour::GateC2::HostControls::Failure) do
      AfterFour::GateC2::HostControls::DockerNetworkBaseline.verify!(
        before: baseline(networks: [bridge]), after: baseline(networks: [])
      )
    end
  end

  def test_rejects_incomplete_baseline_even_when_both_inputs_match
    incomplete = baseline(networks: [bridge]).reject { |key, _value| key == "daemon" }
    error = assert_raises(AfterFour::GateC2::HostControls::Failure) do
      AfterFour::GateC2::HostControls::DockerNetworkBaseline.verify!(before: incomplete, after: incomplete)
    end
    assert_equal "DOCKER_NETWORK_BASELINE_INVALID", error.code
  end
end
