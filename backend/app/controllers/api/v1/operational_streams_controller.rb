require "action_controller/metal/live"

module Api
  module V1
    class OperationalStreamsController < BaseController
      include ActionController::Live
      include IdentitySessionAuthentication
      include PosBusinessAuthorization

      before_action :authenticate_identity_session!

      STREAM_SECONDS = 25
      HEARTBEAT_SECONDS = 5

      def show
        branch_reference = identity_branch_reference(params[:branch_id])
        return render_resource_not_found unless branch_reference
        return unless authorize_pos_business!(
          capability: Identity::Domain::ValueObjects::PosCapability::PREPARATION_WORK_READ,
          branch_reference:,
          resource_branch_reference: branch_reference,
          require_order_read_scope: true
        )

        response.headers["Content-Type"] = "text/event-stream"
        response.headers["Cache-Control"] = "no-cache"
        response.headers["X-Accel-Buffering"] = "no"
        stream.write("event: ready\ndata: {}\n\n")

        cursor = stream_cursor
        deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + STREAM_SECONDS
        last_heartbeat = Process.clock_gettime(Process::CLOCK_MONOTONIC)
        while Process.clock_gettime(Process::CLOCK_MONOTONIC) < deadline
          OperationalEventStreamComposition.events(branch_id: branch_reference.value, since: cursor).each do |event|
            stream.write("event: #{event.fetch(:type)}\ndata: #{event.to_json}\n\n")
            candidate = Time.iso8601(event.fetch(:updated_at))
            cursor = candidate if candidate > cursor
          end
          now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
          if now - last_heartbeat >= HEARTBEAT_SECONDS
            stream.write(": heartbeat\n\n")
            last_heartbeat = now
          end
          sleep 1
        end
      rescue IOError, Errno::EPIPE
        # The browser closed the stream; no application error is actionable.
      ensure
        response.stream.close
      end

      private

      def stream_cursor
        raw = params[:since].presence
        parsed = raw && Time.iso8601(raw)
        parsed || 1.second.ago
      rescue ArgumentError
        1.second.ago
      end

      def identity_branch_reference(value)
        Identity::Application::Contracts::IdentityBranchReference.new(value)
      rescue ArgumentError
        nil
      end
    end
  end
end
