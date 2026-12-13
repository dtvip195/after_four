require "securerandom"

module Reporting
  module Infrastructure
    module Persistence
      class ActiveRecordDailyClosingRepository
        include Application::Ports::DailyClosingRepository

        def initialize(audit_log:)
          @audit_log = audit_log
        end

        def history(organization_id:, branch_id:, operating_day:)
          DailyClosingReportRecord.where(
            organization_id: organization_id,
            branch_id: branch_id,
            operating_day: operating_day
          ).order(:revision).map { |record| snapshot(record) }.freeze
        end

        def append(
          organization_id:, branch_id:, operating_day:, report_kind:, projection:,
          source_fingerprint:, prepared_by_actor_id:, finalized_by_actor_id:,
          supersedes_report_id:, idempotency_key:, authorization:, now:
        )
          result = nil
          ActiveRecord::Base.transaction(isolation: :serializable) do
            DailyClosingReportRecord.connection.execute(
              "SELECT pg_advisory_xact_lock(hashtextextended(" \
                "#{DailyClosingReportRecord.connection.quote("daily-close:#{branch_id}:#{operating_day}")}, 0))"
            )
            existing = DailyClosingReportRecord.find_by(
              branch_id: branch_id, idempotency_key: idempotency_key
            )
            if existing
              unless existing.organization_id.to_s == organization_id.to_s &&
                  existing.operating_day == operating_day &&
                  existing.report_kind == report_kind &&
                  existing.source_fingerprint == source_fingerprint &&
                  existing.prepared_by_actor_id.to_s == prepared_by_actor_id.to_s &&
                  existing.finalized_by_actor_id.to_s == finalized_by_actor_id.to_s &&
                  existing.supersedes_report_id.to_s == supersedes_report_id.to_s
                raise Domain::Errors::RuleViolation.new(
                  "idempotency_conflict",
                  "Idempotency key was already used for another Daily Closing"
                )
              end
              result = Result.new(report: snapshot(existing), replayed: true)
              next
            end

            revision = DailyClosingReportRecord.where(
              branch_id: branch_id, operating_day: operating_day
            ).maximum(:revision).to_i + 1
            record = DailyClosingReportRecord.create!(
              id: SecureRandom.uuid,
              organization_id: organization_id,
              branch_id: branch_id,
              operating_day: operating_day,
              revision: revision,
              report_kind: report_kind,
              timezone_name: projection.fetch("timezone_name"),
              cutoff_minutes: projection.fetch("cutoff_minutes"),
              window_start: projection.fetch("window_start"),
              window_end: projection.fetch("window_end"),
              source_cutoff: projection.fetch("source_cutoff"),
              source_references: projection.fetch("source_references"),
              source_counts: projection.fetch("source_counts"),
              totals: projection.fetch("totals"),
              blockers: projection.fetch("blockers"),
              source_revision_digest: projection.fetch("source_revision_digest"),
              source_fingerprint: source_fingerprint,
              prepared_by_actor_id: prepared_by_actor_id,
              finalized_by_actor_id: finalized_by_actor_id,
              supersedes_report_id: supersedes_report_id,
              idempotency_key: idempotency_key,
              created_at: now
            )
            audit_log.append(
              branch_id: branch_id,
              actor_id: authorization.actor_id,
              report_kind: report_kind,
              report_id: record.id,
              command_key: idempotency_key,
              metadata: {
                organization_id: organization_id,
                operating_day: operating_day.iso8601,
                revision: revision,
                source_fingerprint: source_fingerprint,
                capability: authorization.capability,
                authority_kind: authorization.authority_kind,
                correlation_id: authorization.correlation_id
              },
              occurred_at: now
            )
            result = Result.new(report: snapshot(record), replayed: false)
          end
          result
        rescue ActiveRecord::RecordNotUnique
          raise Domain::Errors::RuleViolation.new(
            "concurrent_modification", "Daily Closing changed concurrently"
          )
        rescue ActiveRecord::SerializationFailure, ActiveRecord::Deadlocked
          raise Domain::Errors::RuleViolation.new(
            "concurrent_modification", "Daily Closing changed concurrently"
          )
        end

        private

        attr_reader :audit_log

        def snapshot(record)
          Application::Contracts::DailyClosingReport.new(
            id: record.id.to_s,
            organization_id: record.organization_id.to_s,
            branch_id: record.branch_id.to_s,
            operating_day: record.operating_day,
            revision: record.revision,
            report_kind: record.report_kind,
            timezone_name: record.timezone_name,
            cutoff_minutes: record.cutoff_minutes,
            window_start: record.window_start,
            window_end: record.window_end,
            source_cutoff: record.source_cutoff,
            source_references: deep_freeze(record.source_references),
            source_counts: deep_freeze(record.source_counts),
            totals: deep_freeze(record.totals),
            blockers: deep_freeze(record.blockers),
            source_revision_digest: record.source_revision_digest,
            source_fingerprint: record.source_fingerprint,
            prepared_by_actor_id: record.prepared_by_actor_id.to_s,
            finalized_by_actor_id: record.finalized_by_actor_id&.to_s,
            supersedes_report_id: record.supersedes_report_id&.to_s,
            created_at: record.created_at
          )
        end

        def deep_freeze(value)
          case value
          when Hash then value.transform_values { |nested| deep_freeze(nested) }.freeze
          when Array then value.map { |nested| deep_freeze(nested) }.freeze
          else value.freeze
          end
        end
      end
    end
  end
end
