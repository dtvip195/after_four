module Payments
  module Application
    module Ports
      module BeneficiaryConfigurationRepository
        def list(**) = raise NotImplementedError
        def latest_for_branch(**) = raise NotImplementedError
        def find_active(**) = raise NotImplementedError
        def create(**) = raise NotImplementedError
        def revoke(**) = raise NotImplementedError
      end
    end
  end
end
