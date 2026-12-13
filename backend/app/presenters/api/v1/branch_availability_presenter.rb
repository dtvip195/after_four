module Api
  module V1
    class BranchAvailabilityPresenter
      def self.render(snapshot)
        {
          type: "branch_availability",
          id: snapshot.variant_id,
          version: snapshot.version,
          attributes: {
            branch_id: snapshot.branch_id,
            variant_id: snapshot.variant_id,
            product_name: snapshot.product_name,
            variant_name: snapshot.variant_name,
            available: snapshot.available,
            reason: snapshot.last_reason,
            expected_restored_at: snapshot.expected_restored_at&.iso8601(6),
            changed_by_actor_id: snapshot.changed_by_actor_id,
            changed_at: snapshot.changed_at&.iso8601(6)
          }
        }
      end
    end
  end
end
