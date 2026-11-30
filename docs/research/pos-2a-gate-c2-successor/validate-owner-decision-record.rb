# frozen_string_literal: true

require "json"
require_relative "owner-decision-record"

unless ARGV.length == 3
  warn "USAGE: validate-owner-decision-record.rb DECISION_PACKAGE EXPECTED_PACKAGE_SHA256 DECISION_RECORD"
  exit 64
end

package_path, expected_package_sha256, record_path = ARGV

begin
  result = AfterFour::GateC2::OwnerDecisionRecord.assess(
    decision_package_bytes: File.binread(package_path),
    expected_decision_package_sha256: expected_package_sha256,
    decision_record_bytes: File.binread(record_path)
  )
  puts JSON.pretty_generate(result)
rescue AfterFour::GateC2::OwnerDecisionRecord::Failure => error
  warn error.code
  exit 20
rescue Errno::ENOENT, Errno::EACCES, Errno::EISDIR
  warn "OWNER_DECISION_INPUT_UNREADABLE"
  exit 66
end
