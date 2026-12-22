#!/usr/bin/env ruby

require "pathname"
require "yaml"

ROOT = Pathname(__dir__).join("..").expand_path
WORKFLOW = ROOT.join(".github/workflows/quality.yml")
EXPECTED_ACTIONS = {
  "actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1" => "v7",
  "actions/setup-node@8fccf151e3ba8038c300f83b40c8fd1e94f9c5ce" => "v7",
  "ruby/setup-ruby@13841a643d859a0b8166ebb0211afbf488121be4" => "v1"
}.freeze

errors = []
workflow = WORKFLOW.read
action_lines = workflow.lines.grep(/^\s*- uses:/)
observed_actions = []

errors << "Quality workflow contains no external actions" if action_lines.empty?

action_lines.each do |line|
  match = line.match(/^\s*- uses: ([^\s#]+)\s+#\s+(\S+)\s*$/)
  unless match
    errors << "Action must use an exact commit SHA plus release-line comment: #{line.strip}"
    next
  end

  action, release_line = match.captures
  observed_actions << action
  unless action.match?(%r{\A[\w.-]+/[\w.-]+@[0-9a-f]{40}\z})
    errors << "Action is not pinned to a 40-character commit SHA: #{action}"
    next
  end

  expected_release_line = EXPECTED_ACTIONS[action]
  if expected_release_line.nil?
    errors << "Action commit has not been reviewed and allowlisted: #{action}"
  elsif release_line != expected_release_line
    errors << "Action release-line comment mismatch for #{action}: #{release_line.inspect}"
  end
end

missing_actions = EXPECTED_ACTIONS.keys - observed_actions
errors << "Reviewed actions missing from workflow: #{missing_actions.join(", ")}" unless missing_actions.empty?

begin
  workflow_configuration = YAML.safe_load(workflow, aliases: false)
  browser_steps = workflow_configuration.dig("jobs", "frontend-browser", "steps")
  browser_acceptance = Array(browser_steps).find do |step|
    step["name"] == "Run real API browser acceptance"
  end
rescue Psych::Exception
  browser_acceptance = nil
end
browser_run = browser_acceptance&.fetch("run", nil)
allowed_browser_runs = [
  "script/run_pos_frontend_e2e",
  "script/run_disposable_tests --command -- ruby script/run_pos_frontend_e2e",
  "bundle exec ruby script/run_disposable_tests --command -- ruby script/run_pos_frontend_e2e"
]
unless browser_acceptance&.fetch("working-directory", nil) == "backend" &&
    browser_acceptance&.dig("env", "PLATFORM_ADMIN_E2E") == "1" &&
    allowed_browser_runs.include?(browser_run)
  errors << "Real Platform administration browser acceptance must be enabled in its isolated CI database"
end

if errors.empty?
  puts "CI workflow security verification passed (#{action_lines.length} pinned action uses)."
else
  warn errors.join("\n")
  exit 1
end
