module BrandManagement
  module Application
    module UseCases
      class AdministerPlatformDirectory
        def initialize(repository:, lifecycle_policy: Domain::Policies::DirectoryLifecyclePolicy.new)
          @repository = repository
          @lifecycle_policy = lifecycle_policy
        end

        def counts = repository.counts

        def counts_for_brands(brand_ids:)
          repository.counts_for_brands(
            brand_ids: Array(brand_ids).map { |id| required_id(id) }.uniq.freeze
          )
        end

        def list_brands(query: nil, status: nil, limit: 200)
          repository.list_brands(
            query: query.to_s.strip.first(100),
            status: optional_value(status) && lifecycle_policy.normalize_status(status),
            limit: bounded_limit(limit, maximum: 500)
          )
        end

        def find_brand(id:, lock: false)
          repository.find_brand(id: required_id(id), lock:) || raise(KeyError, "Brand not found")
        end

        def find_brand_by_identifier(identifier:, active_only: false, lock: false)
          repository.find_brand_by_identifier(
            identifier: required_text(identifier, 100),
            active_only:,
            lock:
          )
        end

        def update_brand(id:, name: nil, slug: nil, **attributes)
          attributes[:name] = required_text(name, 200) if name
          attributes[:slug] = normalized_slug(slug) if slug
          raise ArgumentError, "no Brand fields supplied" if attributes.empty?

          repository.update_brand(id: required_id(id), attributes: attributes.freeze)
        end

        def transition_brand(id:, status:) = transition(:brand, id:, status:)

        def list_branches(brand_id: nil, limit: 500)
          repository.list_branches(
            brand_id: optional_value(brand_id) && required_id(brand_id),
            limit: bounded_limit(limit, maximum: 1_000)
          )
        end

        def transition_branch(id:, status:) = transition(:branch, id:, status:)

        def active_brand_ids(ids: nil)
          repository.active_brand_ids(ids: ids && Array(ids).map { |id| required_id(id) })
        end

        def all_brand_ids = repository.all_brand_ids

        def branch_in_scope?(brand_id:, branch_id: nil, active_only: true, lock: false)
          repository.branch_in_scope?(
            brand_id: required_id(brand_id),
            branch_id: branch_id && required_id(branch_id),
            active_only:,
            lock:
          )
        end

        def active_branch_in_brand?(branch_id:, brand_id:)
          repository.active_branch_in_brand?(
            branch_id: required_id(branch_id),
            brand_id: required_id(brand_id)
          )
        end

        private

        attr_reader :repository, :lifecycle_policy

        def transition(kind, id:, status:)
          target = lifecycle_policy.normalize_status(status)
          current = kind == :brand ? find_brand(id: required_id(id), lock: true) :
            find_branch(id: required_id(id), lock: true)
          unless lifecycle_policy.transition_allowed?(from: current.status, to: target)
            raise ArgumentError, "closed directory records cannot be reopened"
          end

          repository.public_send("transition_#{kind}", id: current.id, status: target)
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
