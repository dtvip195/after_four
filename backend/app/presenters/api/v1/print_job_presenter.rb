module Api
  module V1
    class PrintJobPresenter
      def self.render(snapshot)
        {
          type: "print_job",
          id: snapshot.id,
          version: snapshot.version,
          attributes: {
            branch_id: snapshot.branch_id,
            original_print_job_id: snapshot.original_print_job_id,
            source_kind: snapshot.source_kind,
            source_id: snapshot.source_id,
            source_number: snapshot.source_number,
            intended_destination: snapshot.intended_destination,
            document: snapshot.document_snapshot,
            document_fingerprint: snapshot.document_fingerprint,
            reprint_reason: snapshot.reprint_reason,
            status: snapshot.status,
            latest_reason: snapshot.latest_reason,
            requested_at: snapshot.requested_at.iso8601(6),
            submitted_at: snapshot.submitted_at&.iso8601(6),
            completed_at: snapshot.completed_at&.iso8601(6)
          }
        }
      end
    end
  end
end
