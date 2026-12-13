module Organization
  module Application
    module Ports
      module PlatformDirectoryRepository
        def counts
          raise NotImplementedError
        end

        def counts_for_brands(brand_ids:)
          raise NotImplementedError
        end

        def list_brands(query:, status:, limit:)
          raise NotImplementedError
        end

        def find_brand(id:, lock: false)
          raise NotImplementedError
        end

        def find_organization(id:, lock: false)
          raise NotImplementedError
        end

        def find_branch(id:, lock: false)
          raise NotImplementedError
        end

        def create_brand(id:, organization_id:, name:, slug:, organization_name:)
          raise NotImplementedError
        end

        def update_brand(id:, attributes:)
          raise NotImplementedError
        end

        def transition_brand(id:, status:)
          raise NotImplementedError
        end

        def list_organizations(brand_id:, limit:)
          raise NotImplementedError
        end

        def create_organization(brand_id:, name:)
          raise NotImplementedError
        end

        def transition_organization(id:, status:)
          raise NotImplementedError
        end

        def list_branches(brand_id:, organization_id:, limit:)
          raise NotImplementedError
        end

        def create_branch(brand_id:, organization_id:, name:, timezone_name:, status: "active")
          raise NotImplementedError
        end

        def transition_branch(id:, status:)
          raise NotImplementedError
        end

        def active_brand_ids(ids: nil)
          raise NotImplementedError
        end

        def organization_ids(brand_id:)
          raise NotImplementedError
        end

        def all_organization_ids
          raise NotImplementedError
        end

        def branch_in_scope?(brand_id:, organization_id:, branch_id:, active_only: true, lock: false)
          raise NotImplementedError
        end

        def active_branch_in_organization?(branch_id:, organization_id:)
          raise NotImplementedError
        end
      end
    end
  end
end
