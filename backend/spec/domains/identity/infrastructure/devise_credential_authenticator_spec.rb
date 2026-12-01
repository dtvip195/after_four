require "rails_helper"

RSpec.describe Identity::Infrastructure::Adapters::DeviseCredentialAuthenticator do
  it "performs one adaptive password comparison for unknown, locked, and suspended accounts" do
    organization = create(:organization_record)
    password = "correct horse battery staple"
    user = create(
      :identity_user_record,
      organization_id: organization.id,
      username: "uniform-authentication-work",
      password: password,
      password_confirmation: password
    )
    authenticator = described_class.new

    expect(Devise::Encryptor).to receive(:compare).exactly(3).times.and_call_original

    authenticator.call(
      organization_id: organization.id,
      username: "unknown-account",
      password: password
    )
    user.update!(locked_at: Time.current)
    authenticator.call(
      organization_id: organization.id,
      username: user.username,
      password: password
    )
    user.update!(locked_at: nil, status: "suspended")
    authenticator.call(
      organization_id: organization.id,
      username: user.username,
      password: password
    )
  end
end
