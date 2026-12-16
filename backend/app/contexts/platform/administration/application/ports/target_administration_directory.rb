module Platform
  module Administration
    module Application
      module Ports
        module TargetAdministrationDirectory
          def assignments_for_brand(brand_id:)
            raise NotImplementedError
          end

          def available_owners
            raise NotImplementedError
          end

          def create_brand(name:, slug:)
            raise NotImplementedError
          end

          def create_owner(owner_code:, display_name:, email:, password:)
            raise NotImplementedError
          end

          def owners(brand_id: nil, limit:)
            raise NotImplementedError
          end

          def root_identity(id:)
            raise NotImplementedError
          end
        end
      end
    end
  end
end
