if Rails.env.test?
  test_configuration = ActiveRecord::Base.configurations.configs_for(
    env_name: "test",
    name: "primary"
  ).configuration_hash

  AfterFour::TestDatabaseSafety.verify_active_record_configuration!(test_configuration)
end
