require "date"
require "digest"
require "json"

module Reporting
  module Application
    module UseCases
      class ManageDailyClosing
        Contracts = Application::Contracts

        def initialize(repository:, source_projection:, boundary_configuration:, clock:)
          @repository = repository
          @source_projection = source_projection
          @boundary_configuration = boundary_configuration
          @clock = clock
        end

        def read(operating_day:, authorization:)
          authorize!(:read, authorization)
          day = parse_day(operating_day)
          history = repository.history(
            organization_id: authorization.organization_id,
            branch_id: authorization.branch_id,
            operating_day: day
          )
          Contracts::DailyClosingResult.new(
            report: history.last, history: history, replayed: false
          )
        end

        def prepare(operating_day:, idempotency_key:, authorization:, session_secret:)
          generate(
            operation: :prepare, report_kind: "provisional", operating_day: operating_day,
            idempotency_key: idempotency_key, authorization: authorization,
            session_secret: session_secret
          )
        end

        def finalize(operating_day:, idempotency_key:, authorization:, session_secret:)
          generate(
            operation: :finalize, report_kind: nil, operating_day: operating_day,
            idempotency_key: idempotency_key, authorization: authorization,
            session_secret: session_secret
          )
        end

        private

        attr_reader :repository, :source_projection, :boundary_configuration, :clock

        def generate(
          operation:, report_kind:, operating_day:, idempotency_key:, authorization:,
          session_secret:
        )
          authorize!(operation, authorization)
          validate_idempotency!(idempotency_key)
          day = parse_day(operating_day)
          now = clock.call.to_time.utc
          cutoff_minutes = boundary_configuration.cutoff_minutes(
            branch_id: authorization.branch_id
          )
          projection = source_projection.call(
            authorization: authorization,
            session_secret: session_secret,
            cutoff_minutes: cutoff_minutes,
            operating_day: day,
            source_cutoff: now
          )
          validate_projection!(projection)
          if operation == :finalize && projection.fetch("blockers").any?
            raise Domain::Errors::RuleViolation.new(
              "daily_closing_blocked",
              "Daily Closing cannot finalize while authoritative blockers remain",
              details: { blockers: projection.fetch("blockers") }
            )
          end

          history = repository.history(
            organization_id: authorization.organization_id,
            branch_id: authorization.branch_id,
            operating_day: day
          )
          prior_official = history.reverse.find { |report| report.report_kind != "provisional" }
          fingerprint = fingerprint_for(day, projection)
          if operation == :finalize && prior_official&.source_fingerprint == fingerprint
            return Contracts::DailyClosingResult.new(
              report: prior_official, history: history, replayed: true
            )
          end

          kind = report_kind || (prior_official ? "correction" : "final")
          result = repository.append(
            organization_id: authorization.organization_id,
            branch_id: authorization.branch_id,
            operating_day: day,
            report_kind: kind,
            projection: projection,
            source_fingerprint: fingerprint,
            prepared_by_actor_id: authorization.actor_id,
            finalized_by_actor_id: operation == :finalize ? authorization.actor_id : nil,
            supersedes_report_id: kind == "correction" ? prior_official.id : nil,
            idempotency_key: idempotency_key,
            authorization: authorization,
            now: now
          )
          updated_history = repository.history(
            organization_id: authorization.organization_id,
            branch_id: authorization.branch_id,
            operating_day: day
          )
          Contracts::DailyClosingResult.new(
            report: result.report, history: updated_history, replayed: result.replayed
          )
        end

        def authorize!(operation, authorization)
          expected = "pos.reporting.daily_close.#{operation}"
          return if Contracts::DailyClosingAuthorization.trusted?(authorization) &&
            authorization.operation == operation && authorization.capability == expected

          raise Domain::Errors::RuleViolation.new("forbidden", "Daily Closing is not authorized")
        end

        def parse_day(value)
          day = value.is_a?(Date) ? value : Date.iso8601(value.to_s)
          raise ArgumentError if day < Date.new(2020, 1, 1) || day > Date.new(2100, 1, 1)

          day
        rescue Date::Error, ArgumentError
          raise Domain::Errors::RuleViolation.new(
            "daily_closing_day_invalid", "Operating Day is invalid"
          )
        end

        def validate_idempotency!(value)
          return if value.is_a?(String) && value.length.between?(16, 200)

          raise Domain::Errors::RuleViolation.new(
            "invalid_request", "A bounded idempotency key is required"
          )
        end

        def validate_projection!(projection)
          valid = projection.is_a?(Hash) && projection.fetch("timezone_name").is_a?(String) &&
            projection.fetch("cutoff_minutes").is_a?(Integer) &&
            projection.fetch("cutoff_minutes").between?(0, 1439) &&
            projection.fetch("source_references").is_a?(Hash) &&
            projection.fetch("source_counts").is_a?(Hash) && projection.fetch("totals").is_a?(Hash) &&
            projection.fetch("blockers").is_a?(Array) &&
            projection.fetch("source_revision_digest").to_s.match?(/\A[0-9a-f]{64}\z/)
          return if valid

          raise Domain::Errors::RuleViolation.new(
            "daily_closing_source_invalid", "Daily Closing source projection is invalid"
          )
        rescue KeyError
          raise Domain::Errors::RuleViolation.new(
            "daily_closing_source_invalid", "Daily Closing source projection is invalid"
          )
        end

        def fingerprint_for(day, projection)
          material = {
            "operating_day" => day.iso8601,
            "timezone_name" => projection.fetch("timezone_name"),
            "cutoff_minutes" => projection.fetch("cutoff_minutes"),
            "source_references" => projection.fetch("source_references"),
            "source_counts" => projection.fetch("source_counts"),
            "totals" => projection.fetch("totals"),
            "blockers" => projection.fetch("blockers"),
            "source_revision_digest" => projection.fetch("source_revision_digest")
          }
          Digest::SHA256.hexdigest(JSON.generate(canonicalize(material)))
        end

        def canonicalize(value)
          case value
          when Hash then value.keys.sort.to_h { |key| [ key, canonicalize(value.fetch(key)) ] }
          when Array then value.map { |item| canonicalize(item) }
          else value
          end
        end
      end
    end
  end
end
