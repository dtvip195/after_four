module Identity
  module Application
    module Ports
      module PrivilegedIdentityAdministration
        def platform_counts(brand_ids:) = raise NotImplementedError
        def owner_identity(id:, lock: false) = raise NotImplementedError
        def update_owner_identity(id:, attributes:) = raise NotImplementedError
        def revoke_owner_access(id:, reason:, now:) = raise NotImplementedError
        def owner_has_active_assignment?(owner_identity_id:) = raise NotImplementedError
        def active_owner_assignment(id:, brand_id:) = raise NotImplementedError
        def workforce_users(brand_ids:, status: nil, limit: 500) = raise NotImplementedError
        def revoke_root_session(root_identity_id:, session_id:, reason:, now:) = raise NotImplementedError
        def active_root_session_count(now:) = raise NotImplementedError
        def active_owner_recipients(brand_id:) = raise NotImplementedError
      end
    end
  end
end
