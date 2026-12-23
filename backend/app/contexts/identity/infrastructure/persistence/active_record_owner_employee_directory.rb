module Identity
  module Infrastructure
    module Persistence
      class ActiveRecordOwnerEmployeeDirectory
        include Application::Ports::OwnerEmployeeDirectory

        User = UserRecord
        OwnerAssignment = OwnerBrandAssignmentRecord

        def initialize(audit_log:, branch_onboarding:, brand_directory:, employee_record:,
          user_employee_link_record:, membership_record:, branch_record:,
          permission_profile_revision_record:, clock: -> { Time.current })
          @audit_log = audit_log
          @branch_onboarding = branch_onboarding
          @brand_directory = brand_directory
          @employee_record = employee_record
          @user_employee_link_record = user_employee_link_record
          @membership_record = membership_record
          @branch_record = branch_record
          @permission_profile_revision_record = permission_profile_revision_record
          @clock = clock
        end

        def call(operation:, owner_identity_id:, brand_id:, input:)
          owner_assignment = OwnerAssignment.find_by(
            owner_identity_id:, brand_id:, status: "active"
          )
          return unless owner_assignment

          send(operation, owner_identity_id:, owner_assignment:, brand_id:, **input)
        rescue ActiveRecord::RecordInvalid => error
          raise error unless error.record.is_a?(employee_record) || error.record.is_a?(User)

          :invalid_input
        end

        private

        attr_reader :audit_log, :branch_onboarding, :brand_directory, :employee_record,
          :user_employee_link_record, :membership_record, :branch_record,
          :permission_profile_revision_record, :clock

        def list_employees(brand_id:, **)
          users = User.where(brand_id:).order(:account_name, :username).limit(500).to_a
          employees = employee_record.where(brand_id:).order(:display_name, :employee_code).limit(500).to_a
          links = user_employee_link_record.where(
            brand_id:, user_id: users.map(&:id), terminated_at: nil
          ).order(effective_from: :desc, id: :desc).to_a.group_by(&:employee_id)
          users_by_id = users.index_by(&:id)
          memberships = memberships_for(users.map(&:id), brand_id:)
          branches = branch_record.where(brand_id:).index_by { |branch| branch.id.to_s }
          linked_user_ids = links.values.flatten.map(&:user_id)

          {
            employees: employees.map do |employee|
              link = links[employee.id]&.first
              user = link && users_by_id[link.user_id]
              snapshot(user:, employee:, memberships: memberships.fetch(user&.id, []), branches:)
            end + users.reject { |user| linked_user_ids.include?(user.id) }.map do |user|
              snapshot(user:, employee: nil, memberships: memberships.fetch(user.id, []), branches:)
            end
          }
        end

        def create_employee(owner_identity_id:, owner_assignment:, brand_id:, **input)
          User.transaction do
            ensure_brand!(brand_id)
            validate_assignments!(
              brand_id:, employee_type: input.fetch(:employee_type), assignments: input.fetch(:assignments)
            )
            employee = employee_record.create!(
              brand_id:,
              employee_code: input.fetch(:employee_code),
              display_name: input.fetch(:display_name),
              phone: input[:phone],
              national_id: input[:national_id],
              date_of_birth: input[:date_of_birth],
              gender: input[:gender],
              address: input[:address],
              province_city: input[:province_city],
              district: input[:district],
              ward: input[:ward],
              note: input[:note],
              employee_type: input.fetch(:employee_type),
              status: input.fetch(:status)
            )
            user = User.create!(
              brand_id:,
              username: input.fetch(:employee_code),
              account_name: input.fetch(:display_name),
              classification: input.fetch(:employee_type),
              password: input.fetch(:password),
              password_confirmation: input.fetch(:password),
              status: input.fetch(:status)
            )
            user_employee_link_record.create!(
              user_id: user.id,
              employee_id: employee.id,
              brand_id:,
              effective_from: now,
              owner_approval_reference: SecureRandom.uuid,
              approved_by_owner_assignment_id: owner_assignment.id
            )
            reconcile_memberships!(
              owner_identity_id:, user:, brand_id:, assignments: input.fetch(:assignments),
              employee_status: employee.status
            )
            append_event!(
              owner_identity_id:, action: "identity.workforce_employee.created",
              target_id: employee.id, metadata: { brand_id:, user_id: user.id }
            )
            snapshot(user:, employee:, memberships: memberships_for([ user.id ], brand_id:).fetch(user.id, []),
              branches: branch_record.where(brand_id:).index_by { |branch| branch.id.to_s })
          end
        end

        def update_employee(owner_identity_id:, owner_assignment:, brand_id:, id:, expected_version:,
          employee_code:, display_name:, phone:, national_id:, date_of_birth:, gender:, address:,
          province_city:, district:, ward:, note:, employee_type:, status:, assignments:)
          User.transaction do
            employee, user = lock_employee_and_user!(brand_id:, id:, owner_assignment:)
            return unless employee && user
            return :stale if employee.lock_version != expected_version
            return :invalid_transition unless lifecycle_allowed?(user.status, status)

            validate_assignments!(brand_id:, employee_type:, assignments:)
            changed_fields = employee.attributes.slice(
              "employee_code", "display_name", "phone", "national_id", "date_of_birth", "gender",
              "address", "province_city", "district", "ward", "note", "employee_type", "status"
            ).each_with_object([]) do |(field, current), changed|
              changed << field if current != employee_value(field, employee_code:, display_name:, phone:,
                national_id:, date_of_birth:, gender:, address:, province_city:, district:, ward:, note:,
                employee_type:, status:)
            end
            employee.update!(
              employee_code:, display_name:, phone:, national_id:, date_of_birth:, gender:, address:,
              province_city:, district:, ward:, note:, employee_type:, status:
            )
            user.update!(
              account_name: display_name,
              classification: employee_type,
              status:,
              security_version: user.security_version + (user.status == status ? 0 : 1)
            )
            revoke_sessions!(user) if user.status != "active"
            reconcile_memberships!(
              owner_identity_id:, user:, brand_id:, assignments:, employee_status: status
            )
            append_event!(
              owner_identity_id:, action: "identity.workforce_employee.updated",
              target_id: employee.id,
              metadata: { brand_id:, user_id: user.id, status:, changed_fields: }
            )
            snapshot(user:, employee:, memberships: memberships_for([ user.id ], brand_id:).fetch(user.id, []),
              branches: branch_record.where(brand_id:).index_by { |branch| branch.id.to_s })
          end
        end

        def lock_employee_and_user!(brand_id:, id:, owner_assignment:)
          employee = employee_record.lock.find_by(id:, brand_id:)
          user = if employee
            link = user_employee_link_record.lock.find_by(
              employee_id: employee.id, brand_id:, terminated_at: nil
            )
            link && User.lock.find_by(id: link.user_id, brand_id:)
          else
            User.lock.find_by(id:, brand_id:)
          end
          return [ employee, user ] if employee && user

          user ||= User.lock.find_by(id:, brand_id:)
          return unless user

          employee = employee_record.lock.find_by(brand_id:, employee_code: user.username)
          employee ||= employee_record.create!(
            brand_id:, employee_code: unique_employee_code(user.username, brand_id),
            display_name: user.account_name, employee_type: user.classification,
            status: normalized_employee_status(user.status)
          )
          user_employee_link_record.create!(
            user_id: user.id, employee_id: employee.id, brand_id:, effective_from: now,
            owner_approval_reference: SecureRandom.uuid,
            approved_by_owner_assignment_id: owner_assignment.id
          ) unless user_employee_link_record.exists?(user_id: user.id, employee_id: employee.id, terminated_at: nil)
          [ employee, user ]
        end

        def unique_employee_code(seed, brand_id)
          return seed unless employee_record.exists?(brand_id:, employee_code: seed)

          suffix = SecureRandom.hex(4)
          "#{seed.first(91)}-#{suffix}"
        end

        def validate_assignments!(brand_id:, employee_type:, assignments:)
          assignments.each do |assignment|
            branch = branch_record.find_by(id: assignment.fetch(:branch_id), brand_id:)
            revision = permission_profile_revision_record.joins(:permission_profile).find_by(
              id: assignment.fetch(:permission_profile_revision_id),
              brand_id:, status: "published",
              permission_profiles: { brand_id:, status: "active" }
            )
            next if branch && revision && assignment_branch_eligible?(branch:, employee_type:)

            raise Application::Ports::OwnerEmployeeDirectory::ScopeViolation,
              "employee assignment is outside the Owner Brand scope"
          end
        end

        def assignment_branch_eligible?(branch:, employee_type:)
          return true if branch.platform_status == "active"
          return false unless branch.platform_status == "suspended" && employee_type == "manager"

          branch_onboarding.manager_assignment_allowed?(branch_id: branch.id, brand_id: branch.brand_id)
        end

        def reconcile_memberships!(owner_identity_id:, user:, brand_id:, assignments:, employee_status:)
          desired = assignments.index_by { |assignment| assignment.fetch(:branch_id) }
          current = membership_record.lock.where(user_id: user.id, brand_id:, status: %w[active suspended]).to_a

          current.each do |membership|
            next if desired.key?(membership.branch_id.to_s)

            membership.update!(status: "ended", ended_at: now, end_reason: "employee_status_or_assignment_updated")
            append_event!(
              owner_identity_id:, action: "access_control.workforce_branch_membership.ended",
              target_id: membership.id,
              metadata: { brand_id:, branch_id: membership.branch_id, user_id: user.id }
            )
          end

          desired.each_value do |assignment|
            branch_id = assignment.fetch(:branch_id)
            revision_id = assignment.fetch(:permission_profile_revision_id)
            membership = current.find { |candidate| candidate.branch_id.to_s == branch_id }
            if membership
              membership.update!(
                permission_profile_revision_id: revision_id,
                status: "active", assigned_at: now, assigned_by_owner_identity_id: owner_identity_id,
                ended_at: nil, end_reason: nil
              )
            else
              membership = membership_record.create!(
                user_id: user.id, brand_id:, branch_id:, permission_profile_revision_id: revision_id,
                status: "active", assigned_at: now, assigned_by_owner_identity_id: owner_identity_id
              )
            end
            append_event!(
              owner_identity_id:, action: "access_control.workforce_branch_membership.assigned",
              target_id: membership.id,
              metadata: { brand_id:, branch_id:, user_id: user.id, permission_profile_revision_id: revision_id }
            )
          end
        end

        def memberships_for(user_ids, brand_id:)
          membership_record.where(user_id: user_ids, brand_id:)
            .where(status: %w[active suspended])
            .includes(permission_profile_revision: :permission_profile)
            .order(:assigned_at, :id).group_by(&:user_id)
        end

        def snapshot(user:, employee:, memberships:, branches:)
          profile_status = employee&.status || normalized_employee_status(user&.status)
          {
            id: employee&.id || user&.id,
            employee_id: employee&.id,
            user_id: user&.id,
            brand_id: employee&.brand_id || user&.brand_id,
            employee_code: employee&.employee_code || user&.username,
            display_name: employee&.display_name || user&.account_name,
            phone: employee&.phone,
            national_id: employee&.national_id,
            date_of_birth: employee&.date_of_birth&.iso8601,
            gender: employee&.gender,
            address: employee&.address,
            province_city: employee&.province_city,
            district: employee&.district,
            ward: employee&.ward,
            note: employee&.note,
            employee_type: employee&.employee_type || user&.classification,
            status: profile_status,
            account_status: user&.status,
            version: employee&.lock_version || user&.lock_version,
            assignments: memberships.map do |membership|
              revision = membership.permission_profile_revision
              branch = branches[membership.branch_id.to_s]
              {
                id: membership.id,
                branch_id: membership.branch_id,
                branch_name: branch&.name,
                permission_profile_revision_id: revision.id,
                permission_profile_name: revision.permission_profile.name,
                permission_profile_version: revision.version,
                status: membership.status
              }
            end
          }
        end

        def lifecycle_allowed?(from, to)
          Identity::Domain::Policies::WorkforceAccountLifecyclePolicy.new.transition_allowed?(
            from: normalized_employee_status(from), to:
          )
        end

        def normalized_employee_status(status)
          %w[active suspended deactivated].include?(status) ? status : "suspended"
        end

        def revoke_sessions!(user)
          transition_time = now
          user.authentication_sessions.where(revoked_at: nil).update_all(
            revoked_at: transition_time,
            revocation_reason: "employee_status_changed",
            updated_at: transition_time
          )
        end

        def ensure_brand!(brand_id)
          raise ActiveRecord::RecordNotFound unless brand_directory.resolve_active(identifier: brand_id, lock: true)
        end

        def append_event!(owner_identity_id:, action:, target_id:, metadata:)
          timestamp = now.utc
          audit_log.append!(
            actor_type: "brand_owner",
            actor_id: owner_identity_id,
            action:,
            target_type: "workforce_account",
            target_id:,
            outcome: "succeeded",
            correlation_id: SecureRandom.uuid,
            policy_version: "brand-workforce-employee-directory-v1",
            metadata:,
            occurred_at: timestamp,
            recorded_at: timestamp
          )
        end

        def now = clock.call

        def employee_value(field, employee_code:, display_name:, phone:, national_id:, date_of_birth:, gender:,
          address:, province_city:, district:, ward:, note:, employee_type:, status:)
          {
            "employee_code" => employee_code,
            "display_name" => display_name,
            "phone" => phone,
            "national_id" => national_id,
            "date_of_birth" => date_of_birth,
            "gender" => gender,
            "address" => address,
            "province_city" => province_city,
            "district" => district,
            "ward" => ward,
            "note" => note,
            "employee_type" => employee_type,
            "status" => status
          }.fetch(field)
        end
      end
    end
  end
end
