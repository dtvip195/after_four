#!/usr/bin/env ruby
# frozen_string_literal: true

require "json"
require_relative "delegated-decision-assessment"

unless ARGV.length == 5
  warn "USAGE: validate-delegated-decision-assessment.rb DECISION_PACKAGE EXPECTED_PACKAGE_SHA256 NULL_TEMPLATE ASSESSMENT EXPECTED_MANDATE_SHA256"
  exit 64
end

package_path, expected_package_sha256, template_path, assessment_path, expected_mandate_sha256 = ARGV
preparation_path = File.join(File.dirname(package_path), "preparation-manifest-build-3-historical.json")

begin
  result = AfterFour::GateC2::DelegatedDecisionAssessment.validate!(
    package_bytes: File.binread(package_path),
    expected_package_sha256: expected_package_sha256,
    null_template_bytes: File.binread(template_path),
    preparation_manifest_bytes: File.binread(preparation_path),
    assessment_bytes: File.binread(assessment_path),
    expected_mandate_sha256: expected_mandate_sha256
  )
  puts JSON.pretty_generate(result)
rescue AfterFour::GateC2::DelegatedDecisionAssessment::Failure => error
  warn error.code
  exit 20
rescue Errno::ENOENT, Errno::EACCES, Errno::EISDIR
  warn "DELEGATED_ASSESSMENT_INPUT_UNREADABLE"
  exit 66
end
