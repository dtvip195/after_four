require "rails_helper"

RSpec.describe "non-mobile session categories" do
  it "uses one Brand Operational cookie for Owner, Manager, and Staff" do
    expect(Rails.configuration.x.identity.session_cookie_name)
      .to eq(Rails.configuration.x.platform_auth.owner_session_cookie_name)
    expect(Rails.configuration.x.identity.session_cookie_name)
      .to eq("after_four_brand_operational")
  end

  it "keeps Platform Root on a separate cookie" do
    expect(Rails.configuration.x.platform_auth.root_session_cookie_name)
      .not_to eq(Rails.configuration.x.identity.session_cookie_name)
  end
end
