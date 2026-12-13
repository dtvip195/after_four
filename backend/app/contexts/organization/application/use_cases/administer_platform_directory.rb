module Organization
  module Application
    module UseCases
      class AdministerPlatformDirectory
        def initialize(repository:, lifecycle_policy: Domain::Policies::DirectoryLifecyclePolicy.new)
          @repository = repository
          @lifecycle_policy = lifecycle_policy
        end

        def counts
          repository.counts
        end

        def counts_for_brands(brand_ids:)
          repository.counts_for_brands(
            brand_ids: Array(brand_ids).map { |id| required_id(id) }.uniq.freeze
          )
        end

        def list_brands(query: nil, status: nil, limit: 200)
          normalized_status = optional_value(status) && lifecycle_policy.normalize_status(status)
          repository.list_brands(
            query: query.to_s.strip.first(100),
            status: normalized_status,
            limit: bounded_limit(limit, maximum: 500)
          )
        end

        def find_brand(id:, lock: false)
          repository.find_brand(id: required_id(id), lock:) || raise(KeyError, "Brand not found")
        end

        def create_brand(name:, slug:, organization_name: nil, id:, organization_id:)
          initial_organization_name = optional_value(organization_name) || name
          repository.create_brand(
            id: required_id(id),
            organization_id: required_id(organization_id),
            name: required_text(name, 200),
            slug: normalized_slug(slug),
            organization_name: required_text(initial_organization_name, 200)
          )
        end

        def update_brand(id:, name: nil, slug: nil)
          attributes = {}
          attributes[:name] = required_text(name, 200) if name
          attributes[:slug] = normalized_slug(slug) if slug
          raise ArgumentError, "no Brand fields supplied" if attributes.empty?

          repository.update_brand(id: required_id(id), attributes: attributes.freeze)
        end

        def transition_brand(id:, status:)
          transition(:brand, id:, status:)
        end

        def list_organizations(brand_id: nil, limit: 300)
          repository.list_organizations(
            brand_id: optional_value(brand_id) && required_id(brand_id),
            limit: bounded_limit(limit, maximum: 500)
          )
        end

        def create_organization(brand_id:, name:)
          brand = find_brand(id: brand_id, lock: true)
          raise ArgumentError, "Brand is not active" unless brand.status == "active"

          repository.create_organization(
            brand_id: brand.id,
            name: required_text(name, 200)
          )
        end

        def transition_organization(id:, status:)
          transition(:organization, id:, status:)
        end

        def list_branches(brand_id: nil, organization_id: nil, limit: 500)
          repository.list_branches(
            brand_id: optional_value(brand_id) && required_id(brand_id),
            organization_id: optional_value(organization_id) && required_id(organization_id),
            limit: bounded_limit(limit, maximum: 1_000)
          )
        end

        def create_branch(brand_id:, organization_id:, name:, timezone_name:, status: "active")
          brand = find_brand(id: brand_id, lock: true)
          raise ArgumentError, "Brand is not active" unless brand.status == "active"
          unless repository.branch_in_scope?(
            brand_id: brand.id,
            organization_id: required_id(organization_id),
            branch_id: nil,
            active_only: true,
            lock: true
          )
            raise KeyError, "Organization is not active in the Brand"
          end

          repository.create_branch(
            brand_id: brand.id,
            organization_id: required_id(organization_id),
            name: required_text(name, 200),
            timezone_name: valid_timezone(timezone_name),
            status: status
          )
        end

        def transition_branch(id:, status:)
          transition(:branch, id:, status:)
        end

        def active_brand_ids(ids: nil)
          repository.active_brand_ids(ids: ids && Array(ids).map { |id| required_id(id) })
        end

        def organization_ids(brand_id:)
          repository.organization_ids(brand_id: required_id(brand_id))
        end

        def all_organization_ids
          repository.all_organization_ids
        end

        def branch_in_scope?(brand_id:, organization_id:, branch_id:, active_only: true, lock: false)
          repository.branch_in_scope?(
            brand_id: required_id(brand_id),
            organization_id: required_id(organization_id),
            branch_id: branch_id && required_id(branch_id),
            active_only:,
            lock:
          )
        end

        def active_branch_in_organization?(branch_id:, organization_id:)
          repository.active_branch_in_organization?(
            branch_id: required_id(branch_id),
            organization_id: required_id(organization_id)
          )
        end

        private

        attr_reader :repository, :lifecycle_policy

        def transition(kind, id:, status:)
          target = lifecycle_policy.normalize_status(status)
          current = case kind
          when :brand then find_brand(id: required_id(id), lock: true)
          when :organization then find_organization(id: required_id(id), lock: true)
          when :branch then find_branch(id: required_id(id), lock: true)
          else raise ArgumentError, "unsupported directory record"
          end
          unless lifecycle_policy.transition_allowed?(from: current.status, to: target)
            raise ArgumentError, "closed directory records cannot be reopened"
          end

          repository.public_send("transition_#{kind}", id: current.id, status: target)
        end

        def find_organization(id:, lock: false)
          repository.find_organization(id:, lock:) || raise(KeyError, "Organization not found")
        end

        def find_branch(id:, lock: false)
          repository.find_branch(id:, lock:) || raise(KeyError, "Branch not found")
        end

        def required_id(value)
          id = value.to_s
          raise ArgumentError, "identifier is required" if id.empty?

          id
        end

        def required_text(value, maximum)
          text = value.to_s.strip
          raise ArgumentError, "text is required" if text.empty? || text.length > maximum

          text
        end

        def normalized_slug(value)
          slug = required_text(value, 100).downcase
          unless slug.match?(/\A[a-z0-9](?:[a-z0-9-]{0,98}[a-z0-9])?\z/)
            raise ArgumentError, "invalid Brand slug"
          end

          slug
        end

        def valid_timezone(value)
          timezone = required_text(value, 100)
          TZInfo::Timezone.get(timezone)
          timezone
        rescue TZInfo::InvalidTimezoneIdentifier
          raise ArgumentError, "invalid timezone"
        end

        def bounded_limit(value, maximum:)
          [ [ Integer(value), 1 ].max, maximum ].min
        end

        def optional_value(value)
          text = value.to_s.strip
          text unless text.empty?
        end
      end
    end
  end
end
