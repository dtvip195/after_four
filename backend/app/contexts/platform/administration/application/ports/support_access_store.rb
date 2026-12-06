module Platform
  module Administration
    module Application
      module Ports
        module SupportAccessStore
          def open_count
            raise NotImplementedError
          end

          def list(brand_id: nil, status: nil, limit: 200)
            raise NotImplementedError
          end

          def create(attributes:)
            raise NotImplementedError
          end

          def approve(id:, brand_id:, membership_id:, now:)
            raise NotImplementedError
          end

          def activate(id:, now:)
            raise NotImplementedError
          end

          def revoke(id:, brand_id: nil, reason:, now:)
            raise NotImplementedError
          end

          def expire(now:)
            raise NotImplementedError
          end
        end
      end
    end
  end
end
