module BrandManagement
  module Infrastructure
    module Persistence
      class ActiveRecordUnitOfWork
        include Application::Ports::UnitOfWork

        def call(&)
          ApplicationRecord.transaction(&)
        rescue ActiveRecord::ActiveRecordError => error
          raise Application::Errors::UnexpectedFailure, error.message
        end
      end
    end
  end
end
