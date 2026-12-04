require "rails_helper"

RSpec.describe Identity::Infrastructure::Adapters::DeviseCredentialAuthenticator do
  it "delegates credential proof and Session issuance as one indivisible authority call" do
    user_id = SecureRandom.uuid
    organization_id = SecureRandom.uuid
    session_id = SecureRandom.uuid
    now = Time.now.utc
    authority = instance_double(
      Identity::Infrastructure::Adapters::PostgresqlAuthenticationAuthority,
      sign_in: {
        "user_id" => user_id,
        "organization_id" => organization_id,
        "session_id" => session_id,
        "session_secret" => "s" * 43,
        "csrf_token" => "c" * 43,
        "idle_expires_at" => now + 30.minutes,
        "absolute_expires_at" => now + 12.hours
      }
    )
    authenticator = described_class.new(authority:)

    issued = authenticator.call(
      organization_id: organization_id,
      username: "owner",
      password: "correct horse battery staple"
    )

    expect(issued.actor).to have_attributes(
      user_id:,
      organization_id:,
      session_id:
    )
    expect(issued.cookie_value).to eq("#{session_id}.#{'s' * 43}")
  end

  it "does not read User credential state through Active Record" do
    organization = create(:organization_record)
    authority = instance_double(
      Identity::Infrastructure::Adapters::PostgresqlAuthenticationAuthority,
      sign_in: nil
    )
    authenticator = described_class.new(authority:)

    expect(Identity::Infrastructure::Persistence::UserRecord).not_to receive(:find_by)

    authenticator.call(
      organization_id: organization.id,
      username: "unknown-account",
      password: "correct horse battery staple"
    )
  end
end
