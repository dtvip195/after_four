module WorkforceAdministrationComposition
  module_function

  def gateway
    Workforce::Infrastructure::Persistence::ActiveRecordAccessAdministration.new
  end
end
