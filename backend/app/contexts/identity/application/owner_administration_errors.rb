module Identity
  module Application
    module OwnerAdministrationErrors
      NotFound = Class.new(StandardError)
      Conflict = Class.new(StandardError)
      InvalidInput = Class.new(StandardError)
      FinalOwnerContinuityRequired = Class.new(StandardError)
      DependencyUnavailable = Class.new(StandardError)
    end
  end
end
