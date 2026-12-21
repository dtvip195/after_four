# frozen_string_literal: true

# Verifies the Owner-approved blue/white palette without scanning Platform Root.
# Root has an intentionally separate dark theme and is excluded by exact paths.

ROOT_PATHS = [
  %r{\Afrontend/src/main-private-root\.tsx\z},
  %r{\Afrontend/src/app/platform-root-app\.tsx\z},
  %r{\Afrontend/src/features/platform-admin/},
].freeze

FORBIDDEN = [
  /#5b3a29/i, /#f7f3ec/i, /#e7d9c7/i, /#25211e/i, /#98542f/i,
  /#fffdf9/i, /#352b25/i, /#efe8de/i, /#665d55/i, /#f1e0d5/i,
  /#d4c8ba/i, /#89796e/i, /#7a4a32/i, /rgb\(37\s+33\s+30/i,
  /(?:text|bg|border)-brand-(?:coffee|warm-white|beige|charcoal|clay)/,
  /--brand-(?:coffee|warm-white|beige|charcoal|clay)/,
].freeze

def root_path?(path)
  ROOT_PATHS.any? { |pattern| pattern.match?(path) }
end

def legacy_global_line?(path, line_number)
  return false unless path == "frontend/src/styles/globals.css"

  # Keep only the established Root aliases and the Root fallback token block
  # outside the public palette scan. The public `.public-theme` block remains
  # fully covered by the forbidden-token checks below.
  (36..48).cover?(line_number) || (114..117).cover?(line_number) || (124..177).cover?(line_number)
end

files = Dir["frontend/src/**/*.{css,js,jsx,ts,tsx,svg}"] + Dir["apps/mobile/**/*.{css,js,jsx,ts,tsx,svg,json}"]
violations = []

files.each do |file|
  relative = file.delete_prefix("./")
  next if relative.split("/").include?("node_modules")
  next if root_path?(relative)

  File.readlines(file, chomp: true).each_with_index do |line, index|
    next if legacy_global_line?(relative, index + 1)
    next unless FORBIDDEN.any? { |pattern| pattern.match?(line) }

    violations << "#{relative}:#{index + 1}: #{line.strip}"
  end
end

if violations.empty?
  puts "UI palette guard passed: public web and mobile sources contain no forbidden brown tokens."
  exit 0
end

warn "UI palette guard failed. Brown tokens are allowed only in the exact Platform Root paths."
warn violations.join("\n")
exit 1
