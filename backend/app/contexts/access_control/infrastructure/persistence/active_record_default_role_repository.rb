module AccessControl
  module Infrastructure
    module Persistence
      class ActiveRecordDefaultRoleRepository
        include Application::Ports::DefaultRoleRepository

        Profile = PermissionProfileRecord
        Revision = PermissionProfileRevisionRecord
        Grant = PermissionGrantRecord
        ReportGrant = ReportPermissionGrantRecord

        def initialize(brand_lock:, clock: -> { Time.current })
          @brand_lock = brand_lock
          @clock = clock
        end

        def provision(brand_id:, created_by_platform_root_identity_id:, roles:)
          brand_lock.synchronize(brand_id:) do
            provisioned = {}

            roles.each do |role|
              profile = Profile.find_or_initialize_by(brand_id:, system_key: role.key)
              if profile.new_record?
                profile.assign_attributes(
                  name: role.name,
                  description: role.description,
                  status: "active"
                )
                profile.save!
              else
                verify_profile!(profile, role)
              end

              revision = profile.revisions.find_by(version: 1)
              revision ||= create_revision!(
                profile:,
                role:,
                provisioned:,
                created_by_platform_root_identity_id:
              )
              verify_revision!(revision, role, provisioned)
              provisioned.fetch(role.key) { provisioned[role.key] = revision }
            end

            provisioned.transform_values(&:id).freeze
          end
        end

        private

        attr_reader :brand_lock, :clock

        def create_revision!(profile:, role:, provisioned:, created_by_platform_root_identity_id:)
          revision = Revision.create!(
            permission_profile: profile,
            brand_id: profile.brand_id,
            version: 1,
            status: "published",
            parent_permission_profile_revision: role.parent_key && provisioned.fetch(role.parent_key),
            created_by_platform_root_identity_id:,
            published_at: clock.call.utc
          )
          role.direct_capabilities.each do |capability_code|
            Grant.create!(permission_profile_revision: revision, capability_code:)
          end
          role.report_grants.each do |attributes|
            ReportGrant.create!(permission_profile_revision: revision, **attributes)
          end
          revision
        end

        def verify_profile!(profile, role)
          expected = [ role.name, role.description, "active" ]
          actual = [ profile.name, profile.description, profile.status ]
          raise ActiveRecord::RecordInvalid.new(profile) unless actual == expected
        end

        def verify_revision!(revision, role, provisioned)
          expected_parent_id = role.parent_key && provisioned.fetch(role.parent_key).id
          valid = revision.status == "published" &&
            revision.parent_permission_profile_revision_id == expected_parent_id &&
            revision.permission_grants.order(:capability_code).pluck(:capability_code) ==
              role.direct_capabilities.sort &&
            revision.report_permission_grants.order(
              :report_category, :period_scope, :branch_scope
            ).pluck(:report_category, :period_scope, :branch_scope) ==
              role.report_grants.map do |grant|
                [ grant.fetch(:report_category), grant.fetch(:period_scope), grant.fetch(:branch_scope) ]
              end.sort
          raise ActiveRecord::RecordInvalid.new(revision) unless valid
        end
      end
    end
  end
end
