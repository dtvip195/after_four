module Preparation
  module Infrastructure
    module Adapters
      class ActiveRecordSettlementDispatchGateway
        include Application::Ports::SettlementDispatchGateway

        Snapshot = Application::Ports::SettlementDispatchGateway::Snapshot
        CREATE_HANDOFF_SQL = <<~SQL.freeze
          SELECT public.preparation_create_settlement_handoff($1::uuid) AS dispatch_id
        SQL

        def initialize(
          dispatch_repository: Persistence::ActiveRecordDispatchRepository.new,
          id_generator: -> { SecureRandom.uuid },
          record_class: Persistence::DispatchRecord,
          connection_class: ApplicationRecord
        )
          @dispatch_repository = dispatch_repository
          @id_generator = id_generator
          @record_class = record_class
          @connection_class = connection_class
        end

        def find_by_order_id(order_id)
          dispatch = dispatch_repository.find_by_order_id(order_id)
          dispatch && snapshot(dispatch)
        end

        def request_for_settlement(order_id:, payment_id:, branch_id:, now:)
          dispatch_id = raw_connection.exec_params(CREATE_HANDOFF_SQL, [ id_generator.call ])
            .first.fetch("dispatch_id")
          result = snapshot(record_class.find(dispatch_id))
          unless result.order_id == order_id.to_s && result.payment_id == payment_id.to_s &&
              result.branch_id == branch_id.to_s && result.status == "pending"
            raise ActiveRecord::RecordNotFound,
              "Settlement-created Preparation Dispatch does not match the requested handoff"
          end

          result
        rescue PG::Error => error
          raise ActiveRecord::StatementInvalid, error.message
        end

        private

        attr_reader :dispatch_repository, :id_generator, :record_class, :connection_class

        def raw_connection
          connection_class.connection.raw_connection
        end

        def snapshot(dispatch)
          Snapshot.new(
            id: dispatch.id.to_s,
            order_id: dispatch.order_id,
            payment_id: dispatch.payment_id,
            branch_id: dispatch.branch_id,
            status: dispatch.status
          )
        end
      end
    end
  end
end
