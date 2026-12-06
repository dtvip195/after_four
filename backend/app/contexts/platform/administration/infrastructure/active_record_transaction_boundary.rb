module Platform
  module Administration
    module Infrastructure
      class ActiveRecordTransactionBoundary
        include Application::Ports::TransactionBoundary

        def call(&block)
          ApplicationRecord.transaction(&block)
        rescue ActiveRecord::RecordNotFound => error
          raise Application::Ports::TransactionBoundary::NotFound, error.message
        rescue ActiveRecord::RecordNotUnique => error
          raise Application::Ports::TransactionBoundary::Conflict, error.message
        rescue ActiveRecord::RecordInvalid => error
          raise Application::Ports::TransactionBoundary::InvalidInput, error.message
        end

        def database_time
          ApplicationRecord.connection.select_value("SELECT statement_timestamp()")
        end
      end
    end
  end
end
