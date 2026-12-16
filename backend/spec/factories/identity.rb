FactoryBot.define do
  factory :identity_user_record,
    class: "Identity::Infrastructure::Persistence::UserRecord" do
    brand_id { association(:brand_record).id }
    sequence(:username) { |number| "identity-user-#{number}" }
    account_name { username }
    classification { "staff" }
    password { "correct horse battery staple" }
    password_confirmation { password }
    status { "active" }
  end
end
