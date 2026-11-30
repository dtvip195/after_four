# frozen_string_literal: true

require_relative "test_helper"

class DockerNetworkBaselineTest < Minitest::Test
  def baseline(networks:, phase: "PRE_BUILD", request_sha: "d" * 64, captured_at: "2026-11-30T00:00:00Z")
    {
      "schema_version" => "after-four-docker-network-baseline-v1",
      "build_request_sha256" => request_sha,
      "phase" => phase,
      "captured_at" => captured_at,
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
    before = baseline(networks: [bridge])
    after = baseline(networks: [bridge], phase: "POST_BUILD", captured_at: "2026-11-30T00:01:00Z")
    result = AfterFour::GateC2::HostControls::DockerNetworkBaseline.verify!(before: before, after: after)
    assert_equal "PASS", result.fetch("status")
    assert_equal [], result.fetch("unexpected_changes")
  end

  def test_fails_closed_for_added_removed_or_changed_network
    changed = baseline(networks: [bridge(gateway: "172.18.0.1")])
    error = assert_raises(AfterFour::GateC2::HostControls::Failure) do
      AfterFour::GateC2::HostControls::DockerNetworkBaseline.verify!(
        before: baseline(networks: [bridge]),
        after: changed.merge("phase" => "POST_BUILD", "captured_at" => "2026-11-30T00:01:00Z")
      )
    end
    assert_equal "DOCKER_NETWORK_BASELINE_CHANGED", error.code

    added = baseline(networks: [bridge, bridge.merge("id" => "b" * 64, "name" => "unexpected")])
    assert_raises(AfterFour::GateC2::HostControls::Failure) do
      AfterFour::GateC2::HostControls::DockerNetworkBaseline.verify!(
        before: baseline(networks: [bridge]),
        after: added.merge("phase" => "POST_BUILD", "captured_at" => "2026-11-30T00:01:00Z")
      )
    end

    assert_raises(AfterFour::GateC2::HostControls::Failure) do
      AfterFour::GateC2::HostControls::DockerNetworkBaseline.verify!(
        before: baseline(networks: [bridge]),
        after: baseline(networks: [], phase: "POST_BUILD", captured_at: "2026-11-30T00:01:00Z")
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


  def test_rejects_request_mismatch
    error = assert_raises(AfterFour::GateC2::HostControls::Failure) do
      AfterFour::GateC2::HostControls::DockerNetworkBaseline.verify!(
        before: baseline(networks: [bridge]),
        after: baseline(networks: [bridge], phase: "POST_BUILD", request_sha: "e" * 64)
      )
    end
    assert_equal "DOCKER_NETWORK_BINDING_MISMATCH", error.code
  end

  def test_rejects_inverted_capture_chronology
    error = assert_raises(AfterFour::GateC2::HostControls::Failure) do
      AfterFour::GateC2::HostControls::DockerNetworkBaseline.verify!(
        before: baseline(networks: [bridge], captured_at: "2026-11-30T00:02:00Z"),
        after: baseline(networks: [bridge], phase: "POST_BUILD", captured_at: "2026-11-30T00:01:00Z")
      )
    end
    assert_equal "DOCKER_NETWORK_CHRONOLOGY_INVALID", error.code
  end
end
