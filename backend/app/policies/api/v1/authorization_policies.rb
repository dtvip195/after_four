module Api
  module V1
    module AuthorizationPolicies
      class SealedApplicationAuthorizationPolicy < ApplicationPolicy
        class << self
          def authorizes(*actions)
            actions.each do |action|
              define_method("#{action}?") { authorized_application_contract? }
            end
          end
        end

        class Scope < ApplicationPolicy::Scope
          def resolve
            request = scope
            unless request.instance_of?(Api::V1::AuthorizationRequest)
              raise Pundit::NotAuthorizedError, "API authorization scope is invalid"
            end

            policy = request_policy(request).new(user, request)
            unless policy.public_send(request.policy_action)
              raise Pundit::NotAuthorizedError, "API authorization scope is denied"
            end

            Api::V1::AuthorizedQueryScope.__send__(:issue, request)
          end

          private

          def request_policy(request)
            Api::V1::ApiAuthorizationRegistry.fetch(
              request.controller_path,
              request.action
            ).policy_class
          end
        end

        private

        def authorized_application_contract?
          return false unless record.instance_of?(Api::V1::AuthorizationRequest)
          return false unless record.principal.equal?(user)
          return false unless registry_entry_matches?

          case record.authentication
          when "identity_session"
            trusted_workforce_context?
          when "owner_session"
            trusted_owner_context?
          when "platform_root_session"
            trusted_platform_context?
          when "brand_authorization"
            trusted_brand_authorization?
          when "business_authorization"
            trusted_business_authorization?
          else
            false
          end
        end

        def trusted_workforce_context?
          Identity::Application::Contracts::TrustedAuthorizationContext.trusted?(user)
        end

        def trusted_owner_context?
          Identity::Application::Contracts::TrustedOwnerContext.trusted?(user) &&
            optional_identifier_matches?(record.brand_id, user.brand_id)
        end

        def trusted_platform_context?
          Identity::Application::Contracts::TrustedPlatformContext.trusted?(user)
        end

        def trusted_brand_authorization?
          authorization = record.authorization
          trusted = Identity::Application::Contracts::BrandAuthorization.trusted?(authorization) ||
            Identity::Application::Contracts::BusinessAuthorization.trusted?(authorization)
          trusted && exact_capability?(authorization) && authorization_matches_principal?(authorization) &&
            optional_identifier_matches?(record.brand_id, authorization.brand_id) &&
            optional_branch_matches_authorization?(authorization)
        end

        def trusted_business_authorization?
          authorization = record.authorization
          return false unless Identity::Application::Contracts::BusinessAuthorization.trusted?(authorization)
          return false unless exact_capability?(authorization)
          return false unless authorization_matches_principal?(authorization)
          return false unless optional_identifier_matches?(record.brand_id, authorization.brand_id)
          return false unless optional_identifier_matches?(record.branch_id, authorization.branch_id)
          return false unless trusted_order_read_scope?(authorization)

          true
        end

        def registry_entry_matches?
          record.resource == record.entry.resource &&
            record.entry.policy_class.equal?(self.class) &&
            Api::V1::ApiAuthorizationRegistry.fetch(record.controller_path, record.action).equal?(record.entry)
        end

        def exact_capability?(authorization)
          authorization.capability.respond_to?(:value) &&
            authorization.capability.value == record.expected_capability
        end

        def authorization_matches_principal?(authorization)
          return false unless authorization.session_id == user.session_id
          return false unless authorization.brand_id == user.brand_id

          if Identity::Application::Contracts::TrustedAuthorizationContext.trusted?(user)
            authorization.user_id == user.user_id &&
              authorization.membership_id == user.workforce_branch_membership_id &&
              (!authorization.respond_to?(:authority_kind) ||
                authorization.authority_kind == :permission_profile)
          elsif Identity::Application::Contracts::TrustedOwnerContext.trusted?(user)
            authorization.authority_kind == :brand_ownership &&
              authorization.membership_id == user.owner_brand_assignment_id &&
              authorization.user_id == user.owner_brand_assignment_id &&
              (!authorization.respond_to?(:branch_id) ||
                authorization.branch_id == user.selected_branch_id)
          else
            false
          end
        end

        def optional_branch_matches_authorization?(authorization)
          return true unless record.branch_id
          return authorization.branch_id == record.branch_id if authorization.respond_to?(:branch_id)

          user.respond_to?(:branch_id) && user.branch_id == record.branch_id
        end

        def optional_identifier_matches?(requested, authorized)
          requested.nil? || (!authorized.nil? && requested == authorized)
        end

        def trusted_order_read_scope?(authorization)
          scope = record.order_read_scope
          return true if record.visibility_scope.nil? && scope.nil?
          return false unless record.visibility_scope == "order_read"

          Orders::Application::Contracts::OrderReadScope.trusted?(scope) &&
            scope.branch_id == authorization.branch_id
        end
      end

      class IdentitySessionPolicy < SealedApplicationAuthorizationPolicy
        authorizes :show, :destroy
      end

      class WorkforceBranchSessionPolicy < SealedApplicationAuthorizationPolicy
        authorizes :index, :update
      end

      class PlatformRootAuthenticationPolicy < SealedApplicationAuthorizationPolicy
        authorizes :show, :destroy, :migration_initialize, :migration_restart,
          :migration_confirm, :step_up_options, :step_up_verify, :factor_options,
          :factor_verify, :factor_revoke, :rotate_recovery_materials
      end

      class OwnerAuthenticationPolicy < SealedApplicationAuthorizationPolicy
        authorizes :show, :destroy, :step_up_options, :step_up_verify
      end

      class OwnerBranchSessionPolicy < SealedApplicationAuthorizationPolicy
        authorizes :show, :update
      end

      class OwnerDashboardPolicy < SealedApplicationAuthorizationPolicy
        authorizes :show
      end

      class OwnerBrandManagementPolicy < SealedApplicationAuthorizationPolicy
        authorizes :list_branches, :create_branch, :update_branch, :transition_branch,
          :list_accounts, :create_account, :transition_account,
          :list_employees, :create_employee, :update_employee
      end

      class PermissionSettingsPolicy < SealedApplicationAuthorizationPolicy
        authorizes :catalogue, :list_profiles, :list_assignments, :directory,
          :create_profile, :create_revision, :publish_revision, :archive_profile,
          :assign_account, :end_assignment
      end

      class OwnerAdministrationPolicy < SealedApplicationAuthorizationPolicy
        authorizes :list_branch_onboarding, :configure_branch, :activate_branch,
          :suspend_branch, :integration_status, :growth_overview, :list_workforce,
          :invite_workforce, :cancel_workforce_invitation, :transition_workforce,
          :issue_workforce_recovery, :create_workforce_delegation,
          :revoke_workforce_delegation, :list_bank_beneficiary_configurations,
          :configure_bank_beneficiary, :revoke_bank_beneficiary_configuration,
          :list_support_access, :approve_support_access, :revoke_support_access,
          :list_governance_proposals, :create_governance_proposal,
          :decide_governance_proposal, :cancel_governance_departure
      end

      class PlatformNotificationPolicy < SealedApplicationAuthorizationPolicy
        authorizes :index, :mark_all_read, :mark_read
      end

      class OwnerNotificationPolicy < SealedApplicationAuthorizationPolicy
        authorizes :index, :mark_all_read, :mark_read
      end

      class WorkforceNotificationPolicy < SealedApplicationAuthorizationPolicy
        authorizes :index, :mark_all_read, :mark_read
      end

      class PlatformAdministrationPolicy < SealedApplicationAuthorizationPolicy
        authorizes :overview, :list_brands, :show_brand, :create_brand,
          :update_brand, :transition_brand, :list_owners, :create_owner,
          :assign_owner_to_brand, :revoke_owner_invitation,
          :emergency_suspend_owner, :decide_owner_governance,
          :update_owner_identity, :list_accounts, :security_center,
          :revoke_root_session, :list_audit_events, :list_support_grants,
          :request_support_access, :activate_support_access,
          :revoke_support_access, :create_managed_device, :approve_managed_device,
          :revoke_managed_device, :settings, :operations
      end

      class WorkforceAdministrationPolicy < SealedApplicationAuthorizationPolicy
        authorizes :create
      end

      class CatalogAdministrationPolicy < SealedApplicationAuthorizationPolicy
        authorizes :index, :create_category, :update_category,
          :transition_category, :create_product, :update_product,
          :create_variant, :update_variant, :transition_variant,
          :create_modifier_group, :update_modifier_group,
          :transition_modifier_group, :create_modifier_option,
          :update_modifier_option, :transition_modifier_option,
          :upsert_modifier_application, :create_price, :update_price,
          :submit_price, :publish_price, :cancel_price, :upsert_assortment,
          :publish_menu
      end

      class CatalogContextPolicy < SealedApplicationAuthorizationPolicy
        authorizes :index
      end

      class PosCatalogContextPolicy < SealedApplicationAuthorizationPolicy
        authorizes :index
      end

      class CatalogPolicy < SealedApplicationAuthorizationPolicy
        authorizes :index, :menu, :quote
      end

      class BranchAvailabilityPolicy < SealedApplicationAuthorizationPolicy
        authorizes :index, :change
      end

      class InventoryPolicy < SealedApplicationAuthorizationPolicy
        authorizes :index, :cost_report, :create_material, :create_supplier,
          :create_recipe, :submit_recipe, :approve_recipe, :activate_recipe,
          :receive_goods, :create_stocktake, :post_stocktake, :record_waste
      end

      class CustomerPolicy < SealedApplicationAuthorizationPolicy
        authorizes :index, :show, :purchase_history, :create, :update,
          :record_consent, :add_note, :open_privacy_case,
          :decide_privacy_case, :anonymize, :associate_order
      end

      class LoyaltyPolicy < SealedApplicationAuthorizationPolicy
        authorizes :show, :redeem, :request_adjustment, :decide_adjustment
      end

      class MobileCommandReconciliationPolicy < SealedApplicationAuthorizationPolicy
        authorizes :create
      end

      class OrderPolicy < SealedApplicationAuthorizationPolicy
        authorizes :index, :show
      end

      class OrderOperationPolicy < SealedApplicationAuthorizationPolicy
        authorizes :create, :add_item, :change_item_quantity, :remove_item,
          :reprice, :change_table_reference, :confirm
      end

      class PaymentPolicy < SealedApplicationAuthorizationPolicy
        authorizes :show, :bank_transfer_instructions
      end

      class PaymentOperationPolicy < SealedApplicationAuthorizationPolicy
        authorizes :confirm_cash, :record_customer_claim,
          :record_bank_observation, :approve_reconciliation,
          :reject_reconciliation, :reopen_reconciliation, :request_refund,
          :approve_refund, :execute_refund, :fail_refund_execution,
          :activity, :recovery
      end

      class OrderCancellationPolicy < SealedApplicationAuthorizationPolicy
        authorizes :show, :create, :approve, :close
      end

      class PreparationRemakePolicy < SealedApplicationAuthorizationPolicy
        authorizes :index, :create, :approve, :queue, :complete
      end

      class CashSessionPolicy < SealedApplicationAuthorizationPolicy
        authorizes :show, :create, :count, :close, :force_close, :dispose,
          :request_handover, :accept_handover, :authorize_movement,
          :execute_movement
      end

      class DailyClosingPolicy < SealedApplicationAuthorizationPolicy
        authorizes :show, :prepare, :finalize
      end

      class PrintJobPolicy < SealedApplicationAuthorizationPolicy
        authorizes :index, :create, :submit, :confirm, :fail, :unknown,
          :fallback
      end

      class PreparationDispatchPolicy < SealedApplicationAuthorizationPolicy
        authorizes :show
      end

      class PreparationTicketPolicy < SealedApplicationAuthorizationPolicy
        authorizes :index, :show
      end

      class PreparationHandoffPolicy < SealedApplicationAuthorizationPolicy
        authorizes :index, :mark_ready, :hand_over, :report_issue
      end

      class PreparationExecutionPolicy < SealedApplicationAuthorizationPolicy
        authorizes :start_item, :complete_item, :complete_ticket
      end
    end
  end
end
