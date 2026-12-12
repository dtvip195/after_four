module Api
  module V1
    module PreparationRemakePresenter
      module_function

      def render(snapshot)
        {
          type: "preparation_remake",
          id: snapshot.fetch(:id),
          attributes: {
            order_id: snapshot.fetch(:order_id),
            cancellation_case_id: snapshot.fetch(:case_id),
            original_preparation_item_id: snapshot.fetch(:original_item_id),
            status: snapshot.fetch(:status),
            reason: snapshot.fetch(:reason),
            requested_by_actor_id: snapshot.fetch(:requested_by_actor_id),
            approved_by_actor_id: snapshot.fetch(:approved_by_actor_id),
            queued_by_actor_id: snapshot.fetch(:queued_by_actor_id),
            completed_by_actor_id: snapshot.fetch(:completed_by_actor_id),
            requested_at: snapshot.fetch(:requested_at).iso8601(6),
            approved_at: snapshot.fetch(:approved_at)&.iso8601(6),
            queued_at: snapshot.fetch(:queued_at)&.iso8601(6),
            completed_at: snapshot.fetch(:completed_at)&.iso8601(6)
          }
        }
      end
    end
  end
end
