module AccessControl
  module Application
    module Ports
      module BranchDirectory
        def active_branch(**) = raise NotImplementedError
        def active_branches(**) = raise NotImplementedError
      end
    end
  end
end
