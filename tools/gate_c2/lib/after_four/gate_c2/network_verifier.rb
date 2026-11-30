# frozen_string_literal: true

module AfterFour
  module GateC2
    class NetworkVerifier
      EXTERNAL_TARGETS = [["1.1.1.1", 443], ["8.8.8.8", 53]].freeze

      def initialize(route_reader: -> { File.binread("/proc/net/route") }, connector: nil, clock: Time)
        @route_reader = route_reader
        @connector = connector || method(:connect)
        @clock = clock
      end

      def verify!(postgres_host:, postgres_port:)
        route = @route_reader.call
        reject!("RUNNER_DEFAULT_ROUTE_PRESENT") if default_route?(route)
        reject!("RUNNER_POSTGRES_UNREACHABLE") unless @connector.call(postgres_host, postgres_port)
        external = EXTERNAL_TARGETS.to_h do |host, port|
          reachable = @connector.call(host, port)
          reject!("RUNNER_EXTERNAL_EGRESS_REACHABLE") if reachable
          ["#{host}:#{port}", "BLOCKED"]
        end
        {
          "status" => "PASS",
          "verified_at" => @clock.now.utc.iso8601,
          "default_route" => false,
          "postgres_endpoint" => "#{postgres_host}:#{postgres_port}",
          "postgres_reachable" => true,
          "external_targets" => external
        }
      rescue Errno::ENOENT, IOError
        reject!("RUNNER_ROUTE_EVIDENCE_UNAVAILABLE")
      end

      private

      def default_route?(route)
        route.lines.drop(1).any? do |line|
          fields = line.split
          fields.length >= 8 && fields[1] == "00000000" && fields[7] == "00000000"
        end
      end

      def connect(host, port)
        Socket.tcp(host, port, connect_timeout: 2) { |socket| socket.close }
        true
      rescue SystemCallError, IOError
        false
      end

      def reject!(code)
        raise Failure.new(code, "Gate C2 runner network verification rejected", 40)
      end
    end
  end
end
