require "rails_helper"

RSpec.describe Api::V1::AuthorizationPolicies::SealedApplicationAuthorizationPolicy do
  let(:inventory) { Api::V1::ApiAuthorizationRegistry.entries.values }
  let(:user_id) { SecureRandom.uuid }
  let(:brand_id) { SecureRandom.uuid }
  let(:branch_id) { SecureRandom.uuid }
  let(:membership_id) { SecureRandom.uuid }
  let(:session_id) { SecureRandom.uuid }

  it "binds every protected policy action to its declared authority contract and capability" do
    inventory.select(&:protected?).each do |entry|
      capability_variants(entry).each do |discriminator, expected_capability|
        principal, authorization = evidence_for(
          entry,
          capability: expected_capability && capability_for_value(entry, expected_capability)
        )
        record = request_for(
          entry, principal:, authorization:, capability_discriminator: discriminator
        )
        policy = entry.policy_class.new(principal, record)

        expect(policy.public_send("#{entry.action}?"))
          .to be(true), "expected #{entry.policy_name}##{entry.action}? to accept sealed evidence for #{discriminator}"
        expect(entry.policy_class.new(nil, record).public_send("#{entry.action}?"))
          .to be(false), "expected #{entry.policy_name}##{entry.action}? to deny unauthenticated access"
        expect(entry.policy_class.new(Object.new, record).public_send("#{entry.action}?"))
          .to be(false), "expected #{entry.policy_name}##{entry.action}? to deny the wrong principal"

        forged_entry = entry.with(resource: "forged_#{entry.resource}")
        forged_resource = request_for(
          forged_entry, principal:, authorization:, capability_discriminator: discriminator
        )
        expect(entry.policy_class.new(principal, forged_resource).public_send("#{entry.action}?"))
          .to be(false), "expected #{entry.policy_name}##{entry.action}? to deny a forged resource contract"

        next unless expected_capability

        missing_authority = request_for(
          entry, principal:, authorization: nil, capability_discriminator: discriminator
        )
        expect(entry.policy_class.new(principal, missing_authority).public_send("#{entry.action}?"))
          .to be(false), "expected #{entry.policy_name}##{entry.action}? to deny missing capability evidence"

        _wrong_session_principal, wrong_session_authorization = evidence_for(
          entry,
          capability: capability_for_value(entry, expected_capability),
          session: SecureRandom.uuid
        )
        wrong_session = request_for(
          entry, principal:, authorization: wrong_session_authorization,
          capability_discriminator: discriminator
        )
        expect(entry.policy_class.new(principal, wrong_session).public_send("#{entry.action}?"))
          .to be(false), "expected #{entry.policy_name}##{entry.action}? to deny wrong-session evidence"

        _wrong_membership_principal, wrong_membership_authorization = evidence_for(
          entry,
          capability: capability_for_value(entry, expected_capability),
          membership: SecureRandom.uuid
        )
        wrong_membership = request_for(
          entry, principal:, authorization: wrong_membership_authorization,
          capability_discriminator: discriminator
        )
        expect(entry.policy_class.new(principal, wrong_membership).public_send("#{entry.action}?"))
          .to be(false), "expected #{entry.policy_name}##{entry.action}? to deny stale membership evidence"

        wrong_brand = request_for(
          entry, principal:, authorization:, brand_id: SecureRandom.uuid,
          capability_discriminator: discriminator
        )
        expect(entry.policy_class.new(principal, wrong_brand).public_send("#{entry.action}?"))
          .to be(false), "expected #{entry.policy_name}##{entry.action}? to deny cross-Brand evidence"

        if entry.authentication == "business_authorization"
          wrong_branch = request_for(
            entry, principal:, authorization:, branch_id: SecureRandom.uuid,
            capability_discriminator: discriminator
          )
          expect(entry.policy_class.new(principal, wrong_branch).public_send("#{entry.action}?"))
            .to be(false), "expected #{entry.policy_name}##{entry.action}? to deny cross-Branch evidence"
        end

        if entry.visibility_scope == "order_read"
          missing_scope = request_for(
            entry, principal:, authorization:, capability_discriminator: discriminator,
            include_visibility_scope: false
          )
          expect(entry.policy_class.new(principal, missing_scope).public_send("#{entry.action}?"))
            .to be(false), "expected #{entry.policy_name}##{entry.action}? to require OrderReadScope"
        end

        _wrong_principal, wrong_authorization = evidence_for(
          entry, capability: wrong_capability_for(entry, expected_capability)
        )
        wrong_record = request_for(
          entry, principal:, authorization: wrong_authorization,
          capability_discriminator: discriminator
        )
        expect(entry.policy_class.new(principal, wrong_record).public_send("#{entry.action}?"))
          .to be(false), "expected #{entry.policy_name}##{entry.action}? to deny a mismatched capability"
      end
    end
  end

  it "resolves every declared collection to a sealed server-derived query scope" do
    inventory.select { |entry| entry.protected? && entry.scope_required }.each do |entry|
      principal, authorization = evidence_for(entry)
      record = request_for(entry, principal:, authorization:)

      resolved = entry.policy_class::Scope.new(principal, record).resolve
      expect(Api::V1::AuthorizedQueryScope.trusted?(resolved)).to be(true)
      expect(resolved).to have_attributes(
        entry: entry,
        principal: principal,
        authorization: authorization,
        order_read_scope: record.order_read_scope,
        expected_capability: entry.expected_capability
      )
      expect(resolved).not_to equal(record)
      expect { entry.policy_class::Scope.new(Object.new, record).resolve }
        .to raise_error(Pundit::NotAuthorizedError)
    end
  end

  it "fails closed for missing authority, wrong Brand, wrong Branch and unsealed contexts" do
    entry = Api::V1::ApiAuthorizationRegistry.fetch("api/v1/orders", "show")
    principal, authorization = evidence_for(entry)

    expect(entry.policy_class.new(principal, request_for(entry, principal:, authorization: nil))).not_to be_show
    expect(entry.policy_class.new(principal, request_for(
      entry, principal:, authorization:, brand_id: SecureRandom.uuid
    ))).not_to be_show
    expect(entry.policy_class.new(principal, request_for(
      entry, principal:, authorization:, branch_id: SecureRandom.uuid
    ))).not_to be_show

    unsealed = Identity::Application::Contracts::BrandAuthenticatedActor.new(
      user_id:, brand_id:, branch_id:, workforce_branch_membership_id: membership_id,
      session_id:, security_version: 1
    )
    expect(entry.policy_class.new(unsealed, request_for(
      entry, principal: unsealed, authorization:
    ))).not_to be_show
  end

  it "does not allow Owner, workforce and Platform Root principals to cross session boundaries" do
    owner_entry = Api::V1::ApiAuthorizationRegistry.fetch("api/v1/owner_dashboard", "show")
    root_entry = Api::V1::ApiAuthorizationRegistry.fetch("api/v1/platform_administration", "overview")
    workforce_entry = Api::V1::ApiAuthorizationRegistry.fetch("api/v1/workforce_branch_sessions", "index")
    owner, = evidence_for(owner_entry)
    root, = evidence_for(root_entry)
    workforce, = evidence_for(workforce_entry)

    expect(owner_entry.policy_class.new(root, request_for(owner_entry, principal: root))).not_to be_show
    expect(root_entry.policy_class.new(owner, request_for(root_entry, principal: owner))).not_to be_overview
    expect(workforce_entry.policy_class.new(owner, request_for(workforce_entry, principal: owner))).not_to be_index
  end

  private

  def evidence_for(entry, capability: nil, session: session_id, membership: membership_id)
    case entry.authentication
    when "identity_session"
      [ workforce_context, nil ]
    when "owner_session"
      [ owner_context, nil ]
    when "platform_root_session"
      [ platform_context, nil ]
    when "brand_authorization"
      [ workforce_context, brand_authorization(
        capability || capability_for(entry), session:, membership:
      ) ]
    when "business_authorization"
      [ workforce_context, business_authorization(
        capability || capability_for(entry), session:, membership:
      ) ]
    else
      raise "unexpected protected authentication: #{entry.authentication}"
    end
  end

  def capability_for(entry)
    capability_for_value(entry, entry.expected_capability)
  end

  def capability_for_value(entry, value)
    if entry.authentication == "brand_authorization"
      Identity::Domain::ValueObjects::BrandCapability.resolve(value)
    else
      Identity::Domain::ValueObjects::PosCapability.resolve(value)
    end
  end

  def wrong_capability_for(entry, expected_capability = entry.expected_capability)
    if entry.authentication == "brand_authorization"
      Identity::Domain::ValueObjects::BrandCapability::CATALOG_READ.equal?(
        capability_for_value(entry, expected_capability)
      ) ?
        Identity::Domain::ValueObjects::BrandCapability::CATALOG_PRODUCT_MANAGE :
        Identity::Domain::ValueObjects::BrandCapability::CATALOG_READ
    else
      Identity::Domain::ValueObjects::PosCapability::ORDERS_READ.equal?(
        capability_for_value(entry, expected_capability)
      ) ?
        Identity::Domain::ValueObjects::PosCapability::PAYMENTS_READ :
        Identity::Domain::ValueObjects::PosCapability::ORDERS_READ
    end
  end

  def capability_variants(entry)
    return entry.capabilities_by_discriminator.to_a if entry.capabilities_by_discriminator

    [ [ nil, entry.expected_capability ] ]
  end

  def workforce_context
    @workforce_context ||= Identity::Application::Contracts::TrustedAuthorizationContext.__send__(
      :issue_from_verified_actor,
      Identity::Application::Contracts::BrandAuthenticatedActor.new(
        user_id:, brand_id:, branch_id:, workforce_branch_membership_id: membership_id,
        session_id:, security_version: 1
      )
    )
  end

  def owner_context
    @owner_context ||= Identity::Application::Contracts::TrustedOwnerContext.__send__(
      :issue,
      owner_identity_id: user_id,
      session_id:,
      security_version: 1,
      brand_id:,
      owner_brand_assignment_id: membership_id,
      selected_branch_id: branch_id
    )
  end

  def platform_context
    @platform_context ||= Identity::Application::Contracts::TrustedPlatformContext.__send__(
      :issue,
      root_identity_id: user_id,
      session_id:,
      security_version: 1
    )
  end

  def brand_authorization(capability, session: session_id, membership: membership_id)
    Identity::Application::Contracts::BrandAuthorization.__send__(
      :issue,
      user_id:,
      session_id: session,
      brand_id:,
      capability:,
      membership_id: membership,
      evaluated_at: Time.current,
      assurance_reference: membership_id,
      correlation_reference: SecureRandom.uuid
    )
  end

  def business_authorization(capability, session: session_id, membership: membership_id)
    Identity::Application::Contracts::BusinessAuthorization.__send__(
      :issue,
      user_id:,
      session_id: session,
      brand_id:,
      branch_id:,
      capability:,
      authority_kind: :permission_profile,
      membership_id: membership,
      granted_capabilities: [ capability.value ],
      employee_id: SecureRandom.uuid,
      evaluated_at: Time.current,
      assurance_reference: membership_id,
      correlation_reference: SecureRandom.uuid,
      role_key: "staff"
    )
  end

  def request_for(entry, principal:, authorization: nil, brand_id: self.brand_id,
    branch_id: self.branch_id, capability_discriminator: nil, include_visibility_scope: true)
    Api::V1::AuthorizationRequest.new(
      entry:,
      principal:,
      authorization:,
      order_read_scope: entry.visibility_scope == "order_read" && include_visibility_scope ?
        order_read_scope : nil,
      capability_discriminator:,
      brand_id: entry.authentication == "platform_root_session" ? nil : brand_id,
      branch_id: %w[brand_authorization business_authorization].include?(entry.authentication) ? branch_id : nil
    )
  end

  def order_read_scope
    @order_read_scope ||= Orders::Application::Contracts::OrderReadScope.__send__(
      :issue,
      mode: :all,
      branch_id:
    )
  end
end
