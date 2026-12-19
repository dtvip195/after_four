require "rails_helper"

RSpec.describe "Platform Root independent Owner and Brand provisioning", type: :request do
  include ActiveSupport::Testing::TimeHelpers

  let(:origin_headers) { { "Origin" => "http://localhost:5173" } }

  before do
    device = Identity::Infrastructure::Persistence::PlatformRootManagedDeviceRecord.create!(
      identity_digest: Digest::SHA256.hexdigest("owner-brand-request-spec-managed-device"),
      label: "Thiết bị kiểm thử Root",
      platform: "macos",
      status: "active",
      registered_at: Time.current - 1.hour,
      approved_at: Time.current - 30.minutes,
      registered_by_platform_root_identity_id: SecureRandom.uuid,
      approved_by_platform_root_identity_id: SecureRandom.uuid,
      approval_reason: "Disposable test enrollment"
    )
    context = Identity::Infrastructure::Security::PlatformRootManagedDeviceIngress::DeviceContext.new(
      id: device.id.to_s, label: device.label, platform: device.platform
    )
    verifier = instance_double(
      Identity::Infrastructure::Security::PlatformRootManagedDeviceIngress,
      enforced?: true,
      verify: context
    )
    allow(PlatformRootIdentityComposition).to receive(:managed_device_ingress).and_return(verifier)
  end

  def totp(secret)
    ROTP::TOTP.new(
      secret,
      issuer: Identity::Infrastructure::Adapters::PinTotpPlatformRootAuthentication::TOTP_ISSUER,
      digits: 6,
      interval: 30
    ).at(Time.current)
  end

  def initialize_and_sign_in
    issued = PlatformRootIdentityComposition.authentication_use_case.call(
      operation: :issue_bootstrap,
      email: "root@example.test",
      display_name: "Platform Root"
    )
    post "/api/v1/platform/root/bootstrap/initialize",
      params: {
        token: issued.payload.fetch(:bootstrap_token),
        account_identifier: "after-four-root",
        pin: "86420975",
        pin_confirmation: "86420975"
      },
      headers: origin_headers,
      as: :json
    secret = response.parsed_body.fetch("manual_entry_key")
    post "/api/v1/platform/root/bootstrap/confirmation",
      params: {
        token: issued.payload.fetch(:bootstrap_token),
        totp_code: totp(secret),
        recovery_materials_acknowledged: true
      },
      headers: origin_headers,
      as: :json
    travel 30.seconds
    post "/api/v1/platform/root/authentication/verification",
      params: {
        account_identifier: "after-four-root",
        pin: "86420975",
        totp_code: totp(secret)
      },
      headers: origin_headers,
      as: :json
    expect(response).to have_http_status(:created), response.body
    @secret = secret
    @csrf = response.parsed_body.dig("session", "csrf_token")
  end

  def root_headers
    origin_headers.merge("X-Platform-CSRF-Token" => @csrf)
  end

  def step_up(action_code, target_id: nil)
    travel 30.seconds
    post "/api/v1/platform/root/step-up/verification",
      params: { action_code:, target_id:, totp_code: totp(@secret) },
      headers: root_headers,
      as: :json
    expect(response).to have_http_status(:ok), response.body
  end

  it "rejects unauthenticated Owner creation before accepting input" do
    expect do
      post "/api/v1/platform/administration/owners",
        params: {
          owner_id: "owner.unauthorized",
          owner_name: "Unauthorized Owner",
          password: "owner correct horse battery staple",
          password_confirmation: "owner correct horse battery staple"
        },
        headers: origin_headers,
        as: :json
    end.not_to change(Identity::Infrastructure::Persistence::OwnerIdentityRecord, :count)

    expect(response).to have_http_status(:unauthorized)
    expect(response.parsed_body.dig("error", "code")).to eq("authentication_required")
  end

  it "creates an unassigned Owner, issues a 72-hour admission invitation, and assigns only on acceptance" do
    travel_to(Time.utc(2026, 12, 15, 4, 0, 0)) do
      initialize_and_sign_in

      step_up("platform.owner.create")
      post "/api/v1/platform/administration/owners",
        params: {
          owner_id: "owner.one",
          owner_name: "Owner One",
          email: "owner.one@example.test",
          password: "owner correct horse battery staple",
          password_confirmation: "owner correct horse battery staple"
        },
        headers: root_headers,
        as: :json
      expect(response).to have_http_status(:created), response.body
      owner_id = response.parsed_body.dig("data", "owner", "id")
      expect(Identity::Infrastructure::Persistence::OwnerBrandAssignmentRecord.count).to eq(0)

      step_up("platform.brand.create")
      post "/api/v1/platform/administration/brands",
        params: { name: "Independent Brand", slug: "independent-root-brand" },
        headers: root_headers,
        as: :json
      expect(response).to have_http_status(:created), response.body
      brand_id = response.parsed_body.dig("data", "brand", "id")
      expect(BrandManagement::Infrastructure::Persistence::BrandRecord.find(brand_id))
        .to have_attributes(name: "Independent Brand", slug: "independent-root-brand")

      step_up("platform.owner.assignment_invitation.create", target_id: brand_id)
      post "/api/v1/platform/administration/brands/#{brand_id}/owners",
        params: { owner_identity_id: owner_id },
        headers: root_headers,
        as: :json
      expect(response).to have_http_status(:created), response.body
      token = response.parsed_body.dig("data", "delivery_token")
      expect(response.parsed_body.dig("data", "invitation", "expires_at"))
        .to eq(72.hours.from_now.iso8601(3))
      expect(Identity::Infrastructure::Persistence::OwnerBrandAssignmentRecord.count).to eq(0)

      post "/api/v1/owner/invitations/acceptance",
        params: {
          token:,
          owner_id: "owner.one",
          password: "owner correct horse battery staple"
        },
        headers: origin_headers,
        as: :json
      expect(response).to have_http_status(:created), response.body
      expect(Identity::Infrastructure::Persistence::OwnerBrandAssignmentRecord.last)
        .to have_attributes(owner_identity_id: owner_id, brand_id:, status: "active")
      assignment_id = Identity::Infrastructure::Persistence::OwnerBrandAssignmentRecord.last.id
      acceptance_event = Platform::Administration::Infrastructure::Persistence::EventRecord.find_by!(
        action: "owner.invitation.accepted",
        target_id: assignment_id
      )
      expect(acceptance_event).to have_attributes(
        actor_type: "brand_owner",
        actor_id: owner_id,
        outcome: "succeeded",
        policy_version: "platform-root-owner-admission-v1"
      )
      retained_evidence = ActiveRecord::Base.connection.select_one(<<~SQL)
        SELECT id, brand_id, owner_identity_id, status, governance_policy_version
        FROM owner_assignment_history
        WHERE id = #{ActiveRecord::Base.connection.quote(assignment_id)}
      SQL
      expect(retained_evidence).to include(
        "id" => assignment_id,
        "brand_id" => brand_id,
        "owner_identity_id" => owner_id,
        "status" => "active",
        "governance_policy_version" => "platform-root-owner-admission-v1"
      )

      post "/api/v1/owner/authentication/verification",
        params: {
          brand_id: "independent-root-brand",
          owner_id: "owner.one",
          password: "owner correct horse battery staple"
        },
        headers: origin_headers,
        as: :json
      expect(response).to have_http_status(:created), response.body
      expect(response.parsed_body.fetch("session")).to include(
        "owner_identity_id" => owner_id,
        "brand_id" => brand_id
      )

      event_count = Platform::Administration::Infrastructure::Persistence::EventRecord
        .where(action: "owner.invitation.accepted", target_id: assignment_id).count
      post "/api/v1/owner/invitations/acceptance",
        params: {
          token:,
          owner_id: "owner.one",
          password: "owner correct horse battery staple"
        },
        headers: origin_headers,
        as: :json
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body.dig("error", "code")).to eq("invalid_invitation")
      expect(Identity::Infrastructure::Persistence::OwnerBrandAssignmentRecord
        .where(owner_identity_id: owner_id).count).to eq(1)
      expect(Platform::Administration::Infrastructure::Persistence::EventRecord
        .where(action: "owner.invitation.accepted", target_id: assignment_id).count)
        .to eq(event_count)
    end
  end

  it "lets Root admit multiple equal Owners to the same Brand without an Owner vote" do
    travel_to(Time.utc(2026, 12, 15, 4, 15, 0)) do
      initialize_and_sign_in

      owner_ids = 3.times.map do |index|
        step_up("platform.owner.create")
        post "/api/v1/platform/administration/owners",
          params: {
            owner_id: "owner.equal.#{index + 1}",
            owner_name: "Equal Owner #{index + 1}",
            email: "owner.equal.#{index + 1}@example.test",
            password: "owner correct horse battery staple",
            password_confirmation: "owner correct horse battery staple"
          },
          headers: root_headers,
          as: :json
        expect(response).to have_http_status(:created), response.body
        response.parsed_body.dig("data", "owner", "id")
      end

      step_up("platform.brand.create")
      post "/api/v1/platform/administration/brands",
        params: { name: "Equal Owners Brand", slug: "equal-owners-brand" },
        headers: root_headers,
        as: :json
      expect(response).to have_http_status(:created), response.body
      brand_id = response.parsed_body.dig("data", "brand", "id")

      owner_ids.each_with_index do |owner_id, index|
        step_up("platform.owner.assignment_invitation.create", target_id: brand_id)
        post "/api/v1/platform/administration/brands/#{brand_id}/owners",
          params: { owner_identity_id: owner_id },
          headers: root_headers,
          as: :json
        expect(response).to have_http_status(:created), response.body

        post "/api/v1/owner/invitations/acceptance",
          params: {
            token: response.parsed_body.dig("data", "delivery_token"),
            owner_id: "owner.equal.#{index + 1}",
            password: "owner correct horse battery staple"
          },
          headers: origin_headers,
          as: :json
        expect(response).to have_http_status(:created), response.body
      end

      assignments = Identity::Infrastructure::Persistence::OwnerBrandAssignmentRecord
        .where(brand_id:, status: "active")
      expect(assignments.count).to eq(3)
      expect(assignments.pluck(:owner_identity_id)).to contain_exactly(*owner_ids)

      root_events = Platform::Administration::Infrastructure::Persistence::EventRecord.where(
        action: "platform.owner.assignment_invitation_created",
        target_type: "owner_invitation"
      )
      expect(root_events.count).to eq(3)
      expect(root_events.pluck(:policy_version).uniq)
        .to eq([ "platform-root-owner-admission-v1" ])

      history = ActiveRecord::Base.connection.select_values(<<~SQL)
        SELECT governance_policy_version
        FROM owner_assignment_history
        WHERE brand_id = #{ActiveRecord::Base.connection.quote(brand_id)}
        ORDER BY effective_from
      SQL
      expect(history).to eq(Array.new(3, "platform-root-owner-admission-v1"))
    end
  end

  it "lets only Root revoke a pending admission invitation and prevents later acceptance" do
    travel_to(Time.utc(2026, 12, 15, 4, 20, 0)) do
      initialize_and_sign_in

      step_up("platform.owner.create")
      post "/api/v1/platform/administration/owners",
        params: {
          owner_id: "owner.revoked",
          owner_name: "Revoked Owner",
          email: "owner.revoked@example.test",
          password: "owner correct horse battery staple",
          password_confirmation: "owner correct horse battery staple"
        },
        headers: root_headers,
        as: :json
      expect(response).to have_http_status(:created), response.body
      owner_id = response.parsed_body.dig("data", "owner", "id")

      step_up("platform.brand.create")
      post "/api/v1/platform/administration/brands",
        params: { name: "Revocation Brand", slug: "revocation-brand" },
        headers: root_headers,
        as: :json
      expect(response).to have_http_status(:created), response.body
      brand_id = response.parsed_body.dig("data", "brand", "id")

      step_up("platform.owner.assignment_invitation.create", target_id: brand_id)
      post "/api/v1/platform/administration/brands/#{brand_id}/owners",
        params: { owner_identity_id: owner_id },
        headers: root_headers,
        as: :json
      expect(response).to have_http_status(:created), response.body
      invitation_id = response.parsed_body.dig("data", "invitation", "id")
      token = response.parsed_body.dig("data", "delivery_token")

      step_up("platform.owner.assignment_invitation.revoke", target_id: invitation_id)
      delete "/api/v1/platform/administration/owner-invitations/#{invitation_id}",
        params: { reason: "Owner admission cancelled by Platform Root" },
        headers: root_headers,
        as: :json
      expect(response).to have_http_status(:ok), response.body
      expect(response.parsed_body.dig("data", "invitation", "status")).to eq("revoked")

      invitation = Identity::Infrastructure::Persistence::OwnerInvitationRecord.find(invitation_id)
      expect(invitation).to have_attributes(status: "revoked", revoked_at: be_present)

      post "/api/v1/owner/invitations/acceptance",
        params: {
          token:,
          owner_id: "owner.revoked",
          password: "owner correct horse battery staple"
        },
        headers: origin_headers,
        as: :json
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body.dig("error", "code")).to eq("invalid_invitation")
      expect(Identity::Infrastructure::Persistence::OwnerBrandAssignmentRecord
        .where(owner_identity_id: owner_id)).to be_empty

      event = Platform::Administration::Infrastructure::Persistence::EventRecord.find_by!(
        action: "platform.owner.assignment_invitation_revoked",
        target_id: invitation_id
      )
      expect(event).to have_attributes(
        actor_type: "platform_root",
        actor_id: be_present,
        outcome: "revoked",
        policy_version: "platform-root-owner-admission-v1"
      )
      expect(event.metadata).to include("brand_id" => brand_id, "owner_identity_id" => owner_id)
    end
  end

  it "requires a live Owner-create step-up before validating or persisting input" do
    travel_to(Time.utc(2026, 12, 15, 4, 30, 0)) do
      initialize_and_sign_in

      post "/api/v1/platform/root/step-up/verification",
        params: { action_code: "platform.owner.create", totp_code: "000000" },
        headers: root_headers,
        as: :json
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body.dig("error", "code")).to eq("totp_invalid")
      expect(response.parsed_body.dig("error", "message"))
        .to eq("Mã xác thực không chính xác. Vui lòng thử lại.")

      expect do
        post "/api/v1/platform/administration/owners",
          params: {
            owner_id: "owner.blocked",
            owner_name: "Blocked Owner",
            email: "owner.blocked@example.test",
            password: "owner correct horse battery staple",
            password_confirmation: "owner correct horse battery staple"
          },
          headers: root_headers,
          as: :json
      end.not_to change(Identity::Infrastructure::Persistence::OwnerIdentityRecord, :count)

      expect(response).to have_http_status(:forbidden)
      expect(response.parsed_body.dig("error", "code")).to eq("step_up_required")

      step_up("platform.owner.create")
      travel 5.minutes + 1.second

      expect do
        post "/api/v1/platform/administration/owners",
          params: {
            owner_id: "owner.expired",
            owner_name: "Expired Owner",
            email: "owner.expired@example.test",
            password: "owner correct horse battery staple",
            password_confirmation: "owner correct horse battery staple"
          },
          headers: root_headers,
          as: :json
      end.not_to change(Identity::Infrastructure::Persistence::OwnerIdentityRecord, :count)

      expect(response).to have_http_status(:forbidden)
      expect(response.parsed_body.dig("error", "code")).to eq("step_up_required")
    end
  end

  it "rejects invalid Owner input atomically without consuming the valid step-up" do
    travel_to(Time.utc(2026, 12, 15, 5, 0, 0)) do
      initialize_and_sign_in
      step_up("platform.owner.create")

      owner_count = Identity::Infrastructure::Persistence::OwnerIdentityRecord.count
      event_count = Platform::Administration::Infrastructure::Persistence::EventRecord
        .where(action: "platform.owner.created").count
      post "/api/v1/platform/administration/owners",
        params: {
          owner_id: "??",
          owner_name: "",
          email: "not-an-email",
          password: "short",
          password_confirmation: "different"
        },
        headers: root_headers,
        as: :json

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body.dig("error", "code")).to eq("invalid_input")
      expect(Identity::Infrastructure::Persistence::OwnerIdentityRecord.count).to eq(owner_count)
      expect(Platform::Administration::Infrastructure::Persistence::EventRecord
        .where(action: "platform.owner.created").count).to eq(event_count)

      post "/api/v1/platform/administration/owners",
        params: {
          owner_id: "owner.corrected",
          owner_name: "Corrected Owner",
          email: "owner.corrected@example.test",
          password: "owner correct horse battery staple",
          password_confirmation: "owner correct horse battery staple"
        },
        headers: root_headers,
        as: :json
      expect(response).to have_http_status(:created), response.body
      expect(Identity::Infrastructure::Persistence::OwnerIdentityRecord.count).to eq(owner_count + 1)
      expect(Platform::Administration::Infrastructure::Persistence::EventRecord
        .where(action: "platform.owner.created").count).to eq(event_count + 1)
    end
  end

  it "returns a Vietnamese field-specific conflict without duplicating Owner or audit records" do
    travel_to(Time.utc(2026, 12, 15, 5, 30, 0)) do
      initialize_and_sign_in
      step_up("platform.owner.create")
      input = {
        owner_id: "owner.duplicate",
        owner_name: "Duplicate Owner",
        email: "owner.duplicate@example.test",
        password: "owner correct horse battery staple",
        password_confirmation: "owner correct horse battery staple"
      }

      post "/api/v1/platform/administration/owners", params: input, headers: root_headers, as: :json
      expect(response).to have_http_status(:created), response.body
      owner_count = Identity::Infrastructure::Persistence::OwnerIdentityRecord.count
      event_count = Platform::Administration::Infrastructure::Persistence::EventRecord
        .where(action: "platform.owner.created").count

      post "/api/v1/platform/administration/owners", params: input, headers: root_headers, as: :json

      expect(response).to have_http_status(:conflict)
      expect(response.parsed_body.dig("error", "code")).to eq("id_taken")
      expect(response.parsed_body.dig("error", "message"))
        .to eq("Mã chủ sở hữu đã tồn tại. Vui lòng sử dụng mã khác.")
      expect(Identity::Infrastructure::Persistence::OwnerIdentityRecord.count).to eq(owner_count)
      expect(Platform::Administration::Infrastructure::Persistence::EventRecord
        .where(action: "platform.owner.created").count).to eq(event_count)
    end
  end

  it "does not expose Root Branch mutation routes" do
    travel_to(Time.utc(2026, 12, 15, 5, 0, 0)) do
      initialize_and_sign_in

      post "/api/v1/platform/administration/branches",
        params: {},
        headers: root_headers,
        as: :json
      expect(response).to have_http_status(:not_found)
    end
  end
end
