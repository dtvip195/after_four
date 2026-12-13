module Orders
  module Application
    module Ports
      module TableReferenceChangeRepository
        Change = Data.define(
          :id, :organization_id, :branch_id, :order_id, :previous_reference,
          :new_reference, :reason, :actor_id, :idempotency_key, :occurred_at
        )

        class DuplicateRequest < StandardError; end

        def find(**) = raise NotImplementedError
        def add(_) = raise NotImplementedError
      end
    end
  end
end
