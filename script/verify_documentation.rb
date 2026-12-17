#!/usr/bin/env ruby

require "cgi"
require "pathname"
require_relative "pos_milestone_2b_current_status_validator"

ROOT = Pathname(__dir__).join("..").expand_path
STATUSES = %w[CANONICAL ACTIVE PROPOSED SUPERSEDED ARCHIVED].freeze
EXCLUDED_MARKDOWN = %w[AGENTS.md].freeze
CANONICAL_PATHS = %w[
  GLOSSARY.md
  docs/README.md
  docs/architecture/after_four_api_contract.md
  docs/architecture/after_four_api_error_catalog.md
  docs/architecture/after_four_architecture_and_adr_index.md
  docs/architecture/after_four_brand_role_authorization_architecture.md
  docs/architecture/after_four_brand_role_permission_mapping.md
  docs/architecture/after_four_business_domain_model.md
  docs/architecture/after_four_canonical_data_and_artifact_register.md
  docs/architecture/after_four_current_capability_inventory.md
  docs/architecture/after_four_data_dictionary.md
  docs/architecture/after_four_data_integrity_rules.md
  docs/architecture/after_four_design_decision_register.md
  docs/architecture/after_four_design_system.md
  docs/architecture/after_four_ddd_foundation.md
  docs/architecture/after_four_erd.md
  docs/architecture/after_four_evidence_provenance_index.md
  docs/architecture/after_four_identity_authorization.md
  docs/architecture/after_four_legacy_cleanup_register.md
  docs/architecture/after_four_owner_decision_baseline.md
  docs/architecture/after_four_payment_model.md
  docs/architecture/after_four_permission_capability_inventory.md
  docs/architecture/after_four_pos_2e_preparation_execution_design.md
  docs/architecture/after_four_pos_frontend_ux_integration.md
  docs/architecture/after_four_project_status_and_milestone_register.md
  docs/architecture/after_four_repository_architecture_audit.md
  docs/architecture/after_four_state_machines.md
  docs/architecture/after_four_workstream_register.md
  docs/development/after_four_testing_standards.md
  docs/archive/README.md
  docs/research/AFTER_FOUR_COMMERCIAL_PROGRAM_EXECUTIVE_REPORT.md
].freeze

def tracked_markdown
  Dir.chdir(ROOT) do
    `git ls-files -z --cached --others --exclude-standard -- '*.md'`.split("\0").reject do |path|
      EXCLUDED_MARKDOWN.include?(path) || path.start_with?(".agents/")
    end
  end
end

def github_anchor(text)
  text = text.gsub(/<[^>]+>/, "")
  text = text.gsub(/`([^`]*)`/, '\\1')
  text = CGI.unescapeHTML(text).downcase
  text = text.gsub(/[^\p{L}\p{N}\s_-]/u, "")
  text.strip.gsub(/\s+/, "-")
end

def without_fenced_code(content)
  fence = nil

  content.each_line.map do |line|
    if fence
      fence = nil if line.match?(/^\s*#{Regexp.escape(fence.fetch(:character))}{#{fence.fetch(:length)},}\s*$/)
      "\n"
    elsif (match = line.match(/^\s*(`{3,}|~{3,})/))
      marker = match[1]
      fence = { character: marker[0], length: marker.length }
      "\n"
    else
      line
    end
  end.join
end

def anchors_for(path)
  counts = Hash.new(0)
  rendered = without_fenced_code(File.read(path))
  anchors = rendered.scan(/^#+\s+(.+)$/).each_with_object([]) do |match, result|
    base = github_anchor(match.first.sub(/\s+#+\s*$/, ""))
    next if base.empty?

    count = counts[base]
    counts[base] += 1
    result << (count.zero? ? base : "#{base}-#{count}")
  end
  anchors.concat(rendered.scan(/<(?:a|[^>]+\sid)\s+[^>]*?(?:name|id)=["']([^"']+)["']/i).flatten)
  anchors.to_set
end

require "set"

errors = []
markdown = tracked_markdown
canonical = []

errors.concat(
  PosMilestone2BCurrentStatusValidator.validate(
    pos_status: ROOT.join("docs/architecture/after_four_pos_business_features_status.md").read,
    project_register: ROOT.join("docs/architecture/after_four_project_status_and_milestone_register.md").read
  )
)

markdown.each do |relative|
  path = ROOT.join(relative)
  content = path.read
  status_lines = content.scan(/^\*\*Document status:\*\*\s+([^\r\n]+?)\s*$/).flatten

  if status_lines.length != 1
    errors << "#{relative}: expected exactly one Document status, found #{status_lines.length}"
    next
  end

  status = status_lines.first
  errors << "#{relative}: invalid Document status #{status.inspect}" unless STATUSES.include?(status)
  archive_record = relative.start_with?("docs/archive/") && relative != "docs/archive/README.md"
  errors << "#{relative}: archive records must be ARCHIVED" if archive_record && status != "ARCHIVED"
  errors << "#{relative}: ARCHIVED documents must live under docs/archive" if status == "ARCHIVED" && !relative.start_with?("docs/archive/")

  canonical << relative if status == "CANONICAL"

  h1 = content.index(/^# /) || 0
  h2 = content.index(/^## /, h1) || content.length
  introduction = content[h1...h2]
  errors << "#{relative}: use Document status plus a specific state label, not top-level Status" if introduction.match?(/^\*\*Status:\*\*/)
end

accepted_adrs = markdown.select do |relative|
  relative.match?(%r{\Adocs/architecture/adr/\d{4}-}) && ROOT.join(relative).read.match?(/^\*\*Decision status:\*\* Accepted\s*$/)
end
expected_canonical = (CANONICAL_PATHS + accepted_adrs).sort
unless canonical.sort == expected_canonical
  errors << "canonical declarations differ from the reviewed allowlist: expected #{expected_canonical.inspect}, got #{canonical.sort.inspect}"
end

anchor_cache = {}
markdown.each do |relative|
  source = ROOT.join(relative)
  without_fenced_code(source.read).scan(/!?\[[^\]]*\]\(([^)]+)\)/).flatten.each do |raw_target|
    target = raw_target.strip.sub(/\s+["'][^"']*["']\s*$/, "")
    target = target[1...-1] if target.start_with?("<") && target.end_with?(">")
    next if target.empty?
    next if target.match?(%r{\A(?:https?|mailto|tel):}i)

    file_part, fragment = target.split("#", 2)
    file_part = CGI.unescape(file_part.to_s)
    linked = file_part.empty? ? source : source.dirname.join(file_part).cleanpath
    unless linked.exist?
      errors << "#{relative}: missing local link target #{target.inspect}"
      next
    end
    next if fragment.nil? || fragment.empty? || linked.directory? || linked.extname.downcase != ".md"

    anchors = anchor_cache[linked.to_s] ||= anchors_for(linked)
    decoded_fragment = CGI.unescape(fragment)
    errors << "#{relative}: missing anchor ##{decoded_fragment} in #{linked.relative_path_from(ROOT)}" unless anchors.include?(decoded_fragment)
  end
end

if errors.empty?
  puts "Documentation verification passed (#{markdown.length} Markdown documents, #{canonical.length} canonical declarations)."
else
  warn errors.join("\n")
  exit 1
end
