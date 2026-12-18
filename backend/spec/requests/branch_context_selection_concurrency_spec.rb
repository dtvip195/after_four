require "rails_helper"

RSpec.describe "Branch context selection concurrency", type: :request do
  self.use_transactional_tests = false

  after do
    connection = ActiveRecord::Base.connection
    truncate_guards.each do |table, trigger|
      connection.execute("ALTER TABLE public.#{table} DISABLE TRIGGER #{trigger}")
    end
    connection.execute("TRUNCATE TABLE public.brands CASCADE")
  ensure
    truncate_guards.reverse_each do |table, trigger|
      connection&.execute("ALTER TABLE public.#{table} ENABLE TRIGGER #{trigger}")
    end
  end

  let(:brand) { create(:brand_record) }
  let(:first_branch) { create(:branch_record, brand:) }
  let(:second_branch) { create(:branch_record, brand:) }
  let(:password) { "correct horse battery staple" }
  let(:user) do
    create(
      :identity_user_record,
      brand_id: brand.id,
      username: "branch-cas-#{SecureRandom.hex(5)}",
      password:,
      password_confirmation: password
    )
  end
  let!(:first_membership) { create_permission_profile_membership(user:, branch: first_branch) }
  let!(:second_membership) { create_permission_profile_membership(user:, branch: second_branch) }

  it "commits exactly one selection and returns authoritative state to the stale request" do
    post "/api/v1/auth/session",
      params: { brand_id: brand.id, username: user.username, password: },
      headers: { "Origin" => "http://localhost:5173" },
      as: :json
    expect(response).to have_http_status(:created), response.body
    cookie = response.headers.fetch("Set-Cookie").split(";", 2).first
    csrf = response.parsed_body.dig("session", "csrf_token")
    get "/api/v1/auth/session/branches", headers: { "Cookie" => cookie }, as: :json
    version = response.parsed_body.fetch("version")
    shared_headers = {
      "Cookie" => cookie,
      "Origin" => "http://localhost:5173",
      "X-CSRF-Token" => csrf,
      "If-Match" => %Q("v#{version}")
    }

    outcomes = race_json_patches(
      path: "/api/v1/auth/session/branch",
      requests: [ first_membership, second_membership ].map do |membership|
        { params: { membership_id: membership.id }, headers: shared_headers }
      end
    )

    expect(outcomes.map(&:first)).to contain_exactly(200, 409)
    selected = outcomes.find { |status, _body| status == 200 }.last
      .dig("data", "attributes", "selected_membership_id")
    stale = outcomes.find { |status, _body| status == 409 }.last
    expect(stale.dig("error", "code")).to eq("branch_context_stale")
    expect(stale.dig("error", "details")).to include(
      "selected_membership_id" => selected,
      "version" => version + 1
    )
    expect(
      Identity::Infrastructure::Persistence::AuthenticationSessionRecord.find_by!(user_id: user.id)
    ).to have_attributes(
      workforce_branch_membership_id: selected,
      branch_context_version: version + 1
    )
  end

  def truncate_guards
    [
      %w[audit_events audit_events_reject_truncate],
      %w[bank_transfer_beneficiary_configurations bank_beneficiary_configurations_reject_truncate],
      %w[employee_branch_assignments employee_branch_assignments_reject_truncate],
      %w[employees employees_reject_truncate],
      %w[brand_audit_events brand_audit_events_reject_truncate],
      %w[platform_administration_events platform_administration_events_reject_truncate],
      %w[user_employee_links user_employee_links_reject_truncate]
    ] + immutable_authority_truncate_guards
  end
end
