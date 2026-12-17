module Orders
  module Application
    module Queries
      class ListCustomerOrders
        Contracts = Application::Contracts
        Port = Application::Ports::OrderReadModel

        def initialize(reader:)
          @reader = reader
        end

        def call(branch_reference:, customer_id:, read_scope:, limit: 100)
          unless branch_reference.instance_of?(Contracts::BranchReference) &&
              customer_id.to_s.match?(Contracts::BranchReference::UUID_PATTERN) &&
              Contracts::OrderReadScope.trusted?(read_scope) &&
              read_scope.branch_id == branch_reference.value &&
              limit.is_a?(Integer) && limit.between?(1, 100)
            raise ArgumentError, "customer Order query is invalid"
          end

          result = reader.list_for_customer(
            branch_reference:, customer_id: customer_id.to_s.downcase,
            limit:, read_scope:
          )
          unless result.is_a?(Port::ListResult) && result.found? &&
              result.facts.all? do |fact|
                fact.is_a?(Port::Fact) &&
                  fact.branch_id == branch_reference.value &&
                  fact.customer_profile_id == customer_id.to_s.downcase
              end
            raise Errors::UnexpectedFailure, Errors::UnexpectedFailure::MESSAGE
          end
          result.facts
        rescue Errors::UnexpectedFailure
          raise
        rescue StandardError, NotImplementedError
          raise Errors::UnexpectedFailure, Errors::UnexpectedFailure::MESSAGE, [], cause: nil
        end

        private

        attr_reader :reader
      end
    end
  end
end
