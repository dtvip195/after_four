FactoryBot.define do
  factory :identity_user_record,
    class: "Identity::Infrastructure::Persistence::UserRecord" do
    organization_id { association(:organization_record).id }
    brand_id do
      Organization::Infrastructure::Persistence::OrganizationRecord.find(organization_id).brand_id
    end
    sequence(:username) { |number| "identity-user-#{number}" }
    account_name { username }
    classification { "staff" }
    password { "correct horse battery staple" }
    password_confirmation { password }
    status { "active" }
  end
end
