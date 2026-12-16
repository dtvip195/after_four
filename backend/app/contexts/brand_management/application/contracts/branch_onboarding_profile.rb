module BrandManagement
  module Application
    module Contracts
      BranchOnboardingProfile = Data.define(
        :id,
        :branch_id,
        :brand_id,
        :onboarding_status,
        :prerequisites,
        :operational_settings,
        :activated_at,
        :suspended_at,
        :lock_version
      )
    end
  end
end
