module BrandManagement
  module Application
    module Ports
      module PlatformDirectoryRepository
        def counts = raise NotImplementedError
        def counts_for_brands(brand_ids:) = raise NotImplementedError
        def list_brands(query: nil, status: nil, limit: 200) = raise NotImplementedError
        def find_brand(id:, lock: false) = raise NotImplementedError
        def find_brand_by_identifier(identifier:, active_only: false, lock: false) =
          raise NotImplementedError
        def find_branch(id:, lock: false) = raise NotImplementedError
        def update_brand(id:, attributes:) = raise NotImplementedError
        def transition_brand(id:, status:) = raise NotImplementedError
        def list_branches(brand_id: nil, limit: 500) = raise NotImplementedError
        def transition_branch(id:, status:) = raise NotImplementedError
        def active_brand_ids(ids: nil) = raise NotImplementedError
        def all_brand_ids = raise NotImplementedError
        def branch_in_scope?(brand_id:, branch_id: nil, active_only: true, lock: false) =
          raise NotImplementedError
        def active_branch_in_brand?(branch_id:, brand_id:) = raise NotImplementedError
      end
    end
  end
end
