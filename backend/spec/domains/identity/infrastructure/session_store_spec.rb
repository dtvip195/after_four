require "rails_helper"

RSpec.describe Identity::Infrastructure::Adapters::ActiveRecordSessionStore do
  subject(:store) { described_class.new }

  let(:password) { "correct horse battery staple" }
  let(:user) do
    create(
      :identity_user_record,
      password:,
      password_confirmation: password
    )
  end

  def issue_session
    Identity::Infrastructure::Adapters::DeviseCredentialAuthenticator.new.call(
      organization_id: user.organization_id,
      username: user.username,
      password:
    )
  end

  it "persists only verifiers and derives the actor from the authenticated session" do
    issued = issue_session
    record = Identity::Infrastructure::Persistence::AuthenticationSessionRecord.find(issued.actor.session_id)

    expect(record.secret_verifier_digest).not_to be_in(issued.cookie_value)
    expect(record.csrf_verifier_digest).not_to eq(issued.csrf_token)
    expect(store.authenticate(cookie_value: issued.cookie_value)).to eq(issued.actor)
    expect(record.reload.idle_expires_at).to be <= issued.absolute_expires_at
  end

  it "fails closed for a forged secret, expiry, revocation, and suspended account" do
    issued = issue_session
    session_id = issued.actor.session_id

    expect(store.authenticate(cookie_value: "#{session_id}.#{'x' * 43}")).to be_nil
    Identity::Infrastructure::Persistence::AuthenticationSessionRecord
      .where(id: session_id).update_all(idle_expires_at: 1.second.ago)
    expect(store.authenticate(cookie_value: issued.cookie_value)).to be_nil

    fresh = issue_session
    expect(store.revoke(cookie_value: fresh.cookie_value, reason: "test")).to be(true)
    expect(store.authenticate(cookie_value: fresh.cookie_value)).to be_nil

    suspended = issue_session
    user.update!(status: "suspended")
    expect(store.authenticate(cookie_value: suspended.cookie_value)).to be_nil

    user.update!(status: "active")
    expect(store.authenticate(cookie_value: suspended.cookie_value)).to be_nil
    expect(
      Identity::Infrastructure::Persistence::AuthenticationSessionRecord.find(suspended.actor.session_id)
    ).to have_attributes(revocation_reason: "account_suspended")
  end

  it "revokes every Session and invalidates retained MFA assurance evidence atomically" do
    first = issue_session
    second = issue_session
    now = Time.now.utc
    Identity::Infrastructure::Persistence::SessionMfaAssuranceRecord.create!(
      session_id: first.actor.session_id,
      user_id: user.id,
      organization_id: user.organization_id,
      action_code: "pos.orders.create",
      factor_class: "test",
      verified_at: now,
      expires_at: now + 5.minutes,
      created_at: now,
      updated_at: now
    )

    expect(store.revoke_all(cookie_value: first.cookie_value, reason: "user_revoked_all")).to eq(2)
    expect(store.authenticate(cookie_value: first.cookie_value)).to be_nil
    expect(store.authenticate(cookie_value: second.cookie_value)).to be_nil
    assurance = Identity::Infrastructure::Persistence::SessionMfaAssuranceRecord.find_by!(
      session_id: first.actor.session_id,
      action_code: "pos.orders.create"
    )
    expect(assurance.invalidated_at).to be >= now
  end

  it "renews idle expiry without extending the immutable absolute lifetime" do
    issued = issue_session
    record = Identity::Infrastructure::Persistence::AuthenticationSessionRecord.find(issued.actor.session_id)
    original_absolute_expiry = record.absolute_expires_at
    record.update_columns(idle_expires_at: 1.minute.from_now)

    actor = store.authenticate(cookie_value: issued.cookie_value)

    expect(actor).to eq(issued.actor)
    expect(record.reload.absolute_expires_at).to eq(original_absolute_expiry)
    expect(record.idle_expires_at).to be <= original_absolute_expiry
  end

  it "validates a live session without changing its renewal evidence" do
    issued = issue_session
    record = Identity::Infrastructure::Persistence::AuthenticationSessionRecord.find(issued.actor.session_id)
    renewal_attributes = %w[last_seen_at idle_expires_at lock_version updated_at]
    before_validation = record.attributes.slice(*renewal_attributes)

    expect(store.validate(cookie_value: issued.cookie_value)).to eq(issued.actor)
    expect(record.reload.attributes.slice(*renewal_attributes)).to eq(before_validation)
    expect(store.validate(cookie_value: "#{issued.actor.session_id}.#{'x' * 43}")).to be_nil
  end

  it "keeps renewing and non-renewing authorization predicates in explicit parity" do
    function_definitions = %w[identity_authenticate_session identity_validate_session].to_h do |name|
      definition = ActiveRecord::Base.connection.select_value(
        "SELECT pg_get_functiondef('public.#{name}(uuid, character varying)'::regprocedure)"
      )
      predicate = definition.match(/IF v_session\.secret_verifier_digest.*?\) THEN/m)&.then { |match| match[0] }
      [ name, predicate&.gsub(/\s+/, " ") ]
    end
    expect(function_definitions.fetch("identity_validate_session")).to eq(
      function_definitions.fetch("identity_authenticate_session")
    )

    valid = issue_session
    expect(store.validate(cookie_value: valid.cookie_value)).to eq(valid.actor)
    expect(store.authenticate(cookie_value: valid.cookie_value)).to eq(valid.actor)

    parity_cases = {
      forged_secret: ->(_record, issued) { "#{issued.actor.session_id}.#{'x' * 43}" },
      revoked: ->(record, issued) {
        record.update_columns(revoked_at: Time.current, revocation_reason: "test")
        issued.cookie_value
      },
      idle_expired: ->(record, issued) {
        record.update_columns(idle_expires_at: 1.second.ago)
        issued.cookie_value
      },
      absolute_expired: ->(record, issued) {
        record.update_columns(idle_expires_at: 2.seconds.ago, absolute_expires_at: 1.second.ago)
        issued.cookie_value
      },
      suspended_user: ->(_record, issued) {
        user.update!(status: "suspended")
        issued.cookie_value
      },
      recently_locked_user: ->(_record, issued) {
        user.update!(locked_at: Time.current)
        issued.cookie_value
      }
    }

    parity_cases.each do |name, invalidate|
      user.update_columns(status: "active", locked_at: nil)
      issued = issue_session
      record = Identity::Infrastructure::Persistence::AuthenticationSessionRecord.find(issued.actor.session_id)
      credential = invalidate.call(record, issued)

      expect(store.validate(cookie_value: credential)).to be_nil, "non-renewing path accepted #{name}"
      expect(store.authenticate(cookie_value: credential)).to be_nil, "renewing path accepted #{name}"
    end
  end

  it "validates CSRF only with the live secret-bound Session" do
    issued = issue_session

    expect(store.verify_csrf(
      actor: issued.actor,
      cookie_value: issued.cookie_value,
      token: issued.csrf_token
    )).to be(true)
    expect(store.verify_csrf(
      actor: issued.actor,
      cookie_value: issued.cookie_value,
      token: "forged"
    )).to be(false)
    store.revoke(cookie_value: issued.cookie_value, reason: "test")
    expect(store.verify_csrf(
      actor: issued.actor,
      cookie_value: issued.cookie_value,
      token: issued.csrf_token
    )).to be(false)
  end
end
