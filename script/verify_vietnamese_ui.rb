#!/usr/bin/env ruby
# frozen_string_literal: true

# Scoped guard for literals that are rendered directly by React and React Native.
# It intentionally scans only JSX text nodes and user-facing string properties;
# identifiers, tests, logs, URLs, and developer-only exception text are outside its scope.
# Add an allowlist entry only for an established proper name or technical abbreviation.

require "yaml"

ROOT = File.expand_path("..", __dir__)
SOURCE_GLOBS = %w[frontend/src/**/*.{ts,tsx} apps/mobile/src/**/*.{ts,tsx}].freeze
LOCALE_GLOB = "backend/config/locales/vi/**/*.yml"
BACKEND_SOURCE_GLOB = "backend/app/**/*.rb"
VISIBLE_PROPERTIES = %w[
  accessibilityHint accessibilityLabel aria-description aria-label description
  headerTitle label placeholder subtitle tabBarLabel title
].freeze
ESTABLISHED_TERMS = %w[
  AFTER FOUR POS QR PIN TOTP UUID VND Passkey WebAuthn Touch\ ID SHA-256 UTC IANA CSRF email Email
].freeze
ENGLISH_WORDS = %w[
  access account action active administration all approve archived assignment audit authoritative backend
  available availability back bank border brand branch browser cancel capability cashier close
  command confirm contact continue control create customer daily data delete description
  disabled draft effective email employee error evidence export failed finalize focus force gross growth handover
  identity idempotency invitation invite loading loyalty manage manager mark menu movement navigation
  new next no notification open operator order owner password payment pending permission platform
  prepare preparation preview print profile provenance read receipt recipe recovery refresh refund reject remake report retry root
  review save search select service settings settlement sign staff status submit submitted success supplier
  suspend suspended system ticket true false unavailable unknown update variant verify version waste worker workforce workspace
].freeze

property_pattern = VISIBLE_PROPERTIES.map { |name| Regexp.escape(name) }.join("|")
attribute_literal = /\b(?:#{property_pattern})\s*=\s*(["'`])([^"'`\n]+)\1/
object_literal = /\b(?:#{property_pattern})\s*:\s*(["'`])([^"'`\n]+)\1/
text_node = />\s*([^<>{}\n][^<>{}\n]*?)\s*</
dialog_literal = /\b(?:window\.)?(?:alert|confirm|prompt)\s*\(\s*(["'`])([^"'`\n]+)\1/
error_literal = /\bnew\s+Error\s*\(\s*(["'`])([^"'`\n]+)\1/
english_pattern = /\b(?:#{ENGLISH_WORDS.join("|")})\b/i
established_pattern = /\b(?:#{ESTABLISHED_TERMS.map { |term| Regexp.escape(term) }.join("|")})\b/

violations = []
SOURCE_GLOBS.flat_map { |glob| Dir.glob(File.join(ROOT, glob)) }.sort.each do |file|
  next if file.include?("/__tests__/") || file.match?(/\.(?:test|spec)\.[^.]+\z/)

  File.readlines(file, encoding: Encoding::UTF_8).each_with_index do |line, index|
    candidates = []
    line.scan(attribute_literal) { |_quote, value| candidates << value }
    line.scan(object_literal) { |_quote, value| candidates << value }
    line.scan(dialog_literal) { |_quote, value| candidates << value }
    line.scan(error_literal) { |_quote, value| candidates << value }
    line.scan(text_node) { |value| candidates << value.first } if File.extname(file) == ".tsx"

    candidates.each do |candidate|
      next if candidate.match?(/[=&|]{2}|=>|\$\{|\?|\b(?:string|unknown|Promise)\b/)
      next if candidate.match?(/\A[a-z0-9]+(?:-[a-z0-9]+)+\z/)

      visible = candidate.strip.gsub(established_pattern, "")
      next unless visible.match?(english_pattern)

      violations << "#{file.delete_prefix("#{ROOT}/")}:#{index + 1}: #{candidate.strip}"
    end
  end
end

def locale_strings(value, path = [], output = [])
  case value
  when Hash
    value.each { |key, child| locale_strings(child, path + [key], output) }
  when Array
    value.each_with_index { |child, index| locale_strings(child, path + [index], output) }
  when String
    output << [path.join("."), value]
  end
  output
end

Dir.glob(File.join(ROOT, LOCALE_GLOB)).sort.each do |file|
  data = YAML.safe_load_file(file, aliases: true)
  locale_strings(data).each do |path, candidate|
    visible = candidate.gsub(/%\{[^}]+\}/, "").gsub(established_pattern, "")
    next unless visible.match?(english_pattern)

    violations << "#{file.delete_prefix("#{ROOT}/")}:#{path}: #{candidate.strip}"
  end
end

backend_message = /\bmessage:\s*(["'])([^"'\n]+)\1/
Dir.glob(File.join(ROOT, BACKEND_SOURCE_GLOB)).sort.each do |file|
  File.readlines(file, encoding: Encoding::UTF_8).each_with_index do |line, index|
    line.scan(backend_message) do |_quote, candidate|
      visible = candidate.gsub(/%\{[^}]+\}/, "").gsub(established_pattern, "")
      next unless visible.match?(english_pattern)

      violations << "#{file.delete_prefix("#{ROOT}/")}:#{index + 1}: #{candidate.strip}"
    end
  end
end

if violations.any?
  warn "Possible untranslated user-facing literals:\n#{violations.uniq.join("\n")}"
  exit 1
end

puts "Vietnamese UI literal guard passed"
