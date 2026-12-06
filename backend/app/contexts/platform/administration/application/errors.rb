module Platform
  module Administration
    module Application
      module Errors
        NotFound = Class.new(StandardError)
        Conflict = Class.new(StandardError)
        InvalidInput = Class.new(StandardError)
        DependencyUnavailable = Class.new(StandardError)
      end
    end
  end
end
