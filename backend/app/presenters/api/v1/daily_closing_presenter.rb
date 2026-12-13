module Api
  module V1
    class DailyClosingPresenter
      MONEY_TOTAL_KEYS = %w[
        gross_settled_sales
        successful_refunds
        net_settled_sales
        cash_receipts
        verified_bank_receipts
        cash_refund_payouts
        bank_refund_payouts
        cash_movement_receipts
        cash_movement_refunds
        cash_top_ups
        drawer_closing_expected
        drawer_closing_actual
        drawer_variance
      ].freeze

      class << self
        def render_result(result)
          {
            type: "daily_closing",
            id: result.report&.id || "none",
            attributes: {
              latest: result.report && render_report(result.report),
              history: result.history.map { |report| render_report(report) },
              replayed: result.replayed
            }
          }
        end

        private

        def render_report(report)
          {
            id: report.id,
            operating_day: report.operating_day.iso8601,
            revision: report.revision,
            report_kind: report.report_kind,
            timezone_name: report.timezone_name,
            cutoff_minutes: report.cutoff_minutes,
            window_start: report.window_start.iso8601(6),
            window_end: report.window_end.iso8601(6),
            source_cutoff: report.source_cutoff.iso8601(6),
            source_references: report.source_references,
            source_counts: report.source_counts,
            totals: render_totals(report.totals),
            blockers: report.blockers,
            source_revision_digest: report.source_revision_digest,
            source_fingerprint: report.source_fingerprint,
            prepared_by_actor_id: report.prepared_by_actor_id,
            finalized_by_actor_id: report.finalized_by_actor_id,
            supersedes_report_id: report.supersedes_report_id,
            created_at: report.created_at.iso8601(6)
          }
        end

        def render_totals(totals)
          totals.to_h do |key, value|
            [ key, MONEY_TOTAL_KEYS.include?(key.to_s) ? money(value) : value ]
          end
        end

        def money(amount)
          { amount: amount.to_s, currency: "VND" }
        end
      end
    end
  end
end
