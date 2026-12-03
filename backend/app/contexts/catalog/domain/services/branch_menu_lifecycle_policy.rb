module Catalog
  module Domain
    module Services
      class BranchMenuLifecyclePolicy
        Transition = Data.define(:status, :published_at)

        def self.after_assortment_change
          Transition.new(status: :draft, published_at: nil)
        end
      end
    end
  end
end
