# frozen_string_literal: true

require_relative "test_helper"

class NetworkVerifierTest < Minitest::Test
  def test_requires_no_default_route_intended_postgres_and_blocked_external_targets
    outcomes = { ["postgres", 5432] => true }
    verifier = AfterFour::GateC2::NetworkVerifier.new(
      route_reader: -> { "Iface Destination Gateway Flags RefCnt Use Metric Mask\neth0 0000000A 00000000 0001 0 0 0 00FFFFFF\n" },
      connector: ->(host, port) { outcomes.fetch([host, port], false) }
    )

    result = verifier.verify!(postgres_host: "postgres", postgres_port: 5432)
    assert_equal "PASS", result.fetch("status")
    assert_equal({ "1.1.1.1:443" => "BLOCKED", "8.8.8.8:53" => "BLOCKED" }, result.fetch("external_targets"))
  end

  def test_rejects_default_route_unreachable_postgres_and_external_egress
    default_route = "Iface Destination Gateway Flags RefCnt Use Metric Mask\neth0 00000000 00000000 0003 0 0 0 00000000\n"
    assert_gate_failure("RUNNER_DEFAULT_ROUTE_PRESENT") do
      AfterFour::GateC2::NetworkVerifier.new(route_reader: -> { default_route }).verify!(postgres_host: "postgres", postgres_port: 5432)
    end

    assert_gate_failure("RUNNER_POSTGRES_UNREACHABLE") do
      AfterFour::GateC2::NetworkVerifier.new(
        route_reader: -> { "header\n" }, connector: ->(_host, _port) { false }
      ).verify!(postgres_host: "postgres", postgres_port: 5432)
    end

    assert_gate_failure("RUNNER_EXTERNAL_EGRESS_REACHABLE") do
      calls = 0
      connector = lambda do |_host, _port|
        calls += 1
        true
      end
      AfterFour::GateC2::NetworkVerifier.new(
        route_reader: -> { "header\n" }, connector: connector
      ).verify!(postgres_host: "postgres", postgres_port: 5432)
    end
  end
end
