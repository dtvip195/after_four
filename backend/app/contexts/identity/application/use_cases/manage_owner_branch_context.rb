module Identity
  module Application
    module UseCases
      class ManageOwnerBranchContext
        def initialize(directory:, session_store:)
          @directory = directory
          @session_store = session_store
        end

        def list(context:)
          return unless trusted_brand_context?(context)

          branches = branch_options(context.brand_id)
          return unless branches

          selected_branch_id = context.selected_branch_id
          unless branches.any? { |branch| branch.id == selected_branch_id }
            selected_branch_id = nil
          end
          Contracts::OwnerBranchContextSnapshot.new(branches:, selected_branch_id:)
        end

        def select(context:, branch_id:)
          return unless trusted_brand_context?(context)
          return unless Contracts::SafeFailureReference.valid_value?(branch_id)

          snapshot = list(context:)
          return unless snapshot&.branches&.any? { |branch| branch.id == branch_id }
          return unless session_store.select(context:, branch_id:)

          Contracts::OwnerBranchContextSnapshot.new(
            branches: snapshot.branches,
            selected_branch_id: branch_id
          )
        end

        private

        attr_reader :directory, :session_store

        def trusted_brand_context?(context)
          Contracts::TrustedOwnerContext.trusted?(context) &&
            context.brand_id.present? && context.owner_brand_assignment_id.present?
        end

        def branch_options(brand_id)
          facts = directory.active_for(brand_id:)
          return unless facts.is_a?(Array)

          options = facts.map { |fact| branch_option(fact) }
          return if options.any?(&:nil?) || options.map(&:id).uniq.length != options.length

          options.freeze
        rescue KeyError, TypeError
          nil
        end

        def branch_option(fact)
          return unless fact.is_a?(Hash)

          id = fact.fetch(:id).to_s
          name = fact.fetch(:name).to_s.strip
          timezone_name = fact.fetch(:timezone_name).to_s
          return unless Contracts::SafeFailureReference.valid_value?(id)
          return if name.empty? || ActiveSupport::TimeZone[timezone_name].nil?

          Contracts::OwnerBranchOption.new(
            id: id.freeze,
            name: name.freeze,
            timezone_name: timezone_name.freeze
          )
        end
      end
    end
  end
end
