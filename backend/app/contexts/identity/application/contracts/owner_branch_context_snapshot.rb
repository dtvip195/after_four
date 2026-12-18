module Identity
  module Application
    module Contracts
      OwnerBranchContextSnapshot = Data.define(:branches, :selected_branch_id, :version) do
        def initialize(branches:, **attributes)
          super(branches: branches.dup.freeze, **attributes)
        end
      end
    end
  end
end
