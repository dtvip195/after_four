module Platform
  module RestoreControl
    module Application
      OrchestrationResult = Data.define(:status, :attempt_id, :target_generation, :fencing_token, :replay)
    end
  end
end
