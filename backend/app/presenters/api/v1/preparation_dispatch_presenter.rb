module Api
  module V1
    class PreparationDispatchPresenter
      def self.render(dispatch)
        {
          type: "preparation_dispatch",
          id: dispatch.id,
          attributes: {
            id: dispatch.id,
            order_id: dispatch.order_id,
            branch_id: dispatch.branch_id,
            status: dispatch.status,
            requested_at: dispatch.requested_at.iso8601(6),
            dispatched_at: dispatch.dispatched_at&.iso8601(6),
            updated_at: dispatch.updated_at.iso8601(6)
          }
        }
      end
    end
  end
end
