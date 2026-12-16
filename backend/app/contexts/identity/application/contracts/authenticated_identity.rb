module Identity
  module Application
    module Contracts
      AuthenticatedIdentity = Data.define(:user_id, :brand_id)
    end
  end
end
