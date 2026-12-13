module Reporting
  module Application
    module Contracts
      DailyClosingReport = Data.define(
        :id, :organization_id, :branch_id, :operating_day, :revision, :report_kind,
        :timezone_name, :cutoff_minutes, :window_start, :window_end, :source_cutoff,
        :source_references, :source_counts, :totals, :blockers,
        :source_revision_digest, :source_fingerprint,
        :prepared_by_actor_id, :finalized_by_actor_id, :supersedes_report_id,
        :created_at
      )
    end
  end
end
