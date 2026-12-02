#!/usr/bin/env ruby
# frozen_string_literal: true

# Read-only validation for the AFTER FOUR Commercial Foundation & Validation
# Program. Costing examples below are synthetic test fixtures only. They are
# not commercial evidence and must never be copied into canonical CSV files.

require "csv"
require "pathname"
require_relative "commercial_program_audit"

ROOT = Pathname(__dir__).join("../../..").expand_path

MAKE_CSV = ROOT.join("docs/architecture/after_four_commercial_v1_make_recipe_bom_input.csv")
BUY_CSV = ROOT.join("docs/architecture/after_four_commercial_v1_buy_finished_procurement_input.csv")
COSTING_CSV = ROOT.join("docs/architecture/after_four_commercial_v1_costing_input.csv")
CE03 = ROOT.join("docs/research/AFTER_FOUR_COMMERCIAL_CE03_OWNER_AUTHORIZATION_BALLOT_REGISTER.md")

ORIGINAL_CE03_BALLOT_IDS = %w[
  CE03-R04-01 CE03-R04-01Q CE03-R04-01P CE03-R04-01R CE03-R04-02
  CE03-R04-03 CE03-R04-04 CE03-R04-05 CE03-R04-05R
  CE03-R05-01 CE03-R05-01Q CE03-R05-01P CE03-R05-01R CE03-R05-02
  CE03-R05-03 CE03-R05-04 CE03-R05-05 CE03-R05-05R
  CE03-BUY-CRO-01 CE03-BUY-CHE-01 CE03-BUY-BRO-01 CE03-BUY-MUF-01
  CE03-BUY-CRO-02 CE03-BUY-CHE-02 CE03-BUY-BRO-02 CE03-BUY-MUF-02
  CE03-BUY-CRO-03 CE03-BUY-CHE-03 CE03-BUY-BRO-03 CE03-BUY-MUF-03
  CE03-BUY-CRO-04 CE03-BUY-CHE-04 CE03-BUY-BRO-04 CE03-BUY-MUF-04
  CE03-BUY-CRO-05 CE03-BUY-CHE-05 CE03-BUY-BRO-05 CE03-BUY-MUF-05
  CE03-BUY-CRO-01R CE03-BUY-CHE-01R CE03-BUY-BRO-01R CE03-BUY-MUF-01R
  CE03-BUY-CRO-03R CE03-BUY-CHE-03R CE03-BUY-BRO-03R CE03-BUY-MUF-03R
  CE03-BUY-CRO-04R CE03-BUY-CHE-04R CE03-BUY-BRO-04R CE03-BUY-MUF-04R
  CE03-BUY-CRO-05R CE03-BUY-CHE-05R CE03-BUY-BRO-05R CE03-BUY-MUF-05R
  CE03-PKG-01 CE03-PKG-02 CE03-PKG-03
  CE03-QPI-01 CE03-QPI-02 CE03-QPI-03 CE03-QPI-04 CE03-QPI-05
  CE03-QPI-06 CE03-QPI-07 CE03-QPI-08 CE03-QPI-09
  CE03-IR-E03 CE03-IR-E04 CE03-SYNC-01
].freeze

DISCOVERY_BALLOT_IDS = %w[
  CE03-BUY-CRO-00D
  CE03-BUY-CHE-00D
  CE03-BUY-BRO-00D
].freeze

PACKAGING_RECORDING_BALLOT_IDS = %w[
  CE03-PKG-01R
  CE03-PKG-02R
  CE03-PKG-03R
].freeze

class ValidationFailure < StandardError; end

def assert(condition, message)
  raise ValidationFailure, message unless condition
end

def rows(path)
  CSV.read(path, headers: true)
end

def expand_control_id(pattern)
  match = pattern.match(/\A(.*)\{([^}]+)\}(.*)\z/)
  return [pattern] unless match

  match[2].split(",").map { |value| "#{match[1]}#{value}#{match[3]}" }
end

def decimal(value, name)
  number = Float(value)
  raise ValidationFailure, "#{name} must be finite and non-negative" unless number.finite? && number >= 0

  number
rescue ArgumentError, TypeError
  raise ValidationFailure, "#{name} must be numeric"
end

def unit_cost(component_costs:, packaging_cost:, direct_purchase_costs:, saleable_portions:)
  costs = component_costs.map.with_index { |value, index| decimal(value, "component_costs[#{index}]") }
  packaging = decimal(packaging_cost, "packaging_cost")
  direct = decimal(direct_purchase_costs, "direct_purchase_costs")
  portions = decimal(saleable_portions, "saleable_portions")
  raise ValidationFailure, "saleable_portions must be greater than zero" unless portions.positive?

  (costs.sum + packaging + direct) / portions
end

def gross_margin(selling_price:, complete_unit_cost:)
  price = decimal(selling_price, "selling_price")
  cost = decimal(complete_unit_cost, "complete_unit_cost")
  raise ValidationFailure, "selling_price must be greater than zero" unless price.positive?

  amount = price - cost
  [amount, amount / price]
end

make = rows(MAKE_CSV)
buy = rows(BUY_CSV)
costing = rows(COSTING_CSV)

assert(make.length == 48, "MAKE row count must be 48")
assert(buy.length == 4, "BUY row count must be 4")
assert(costing.length == 52, "Costing row count must be 52")
assert(costing.map { |row| [row["product"], row["approved_variant"]] }.uniq.length == 52,
       "Costing Product/Variant keys must be unique")
assert(costing.count { |row| row["buy_vs_make_decision"] == "MAKE_IN_HOUSE" } == 48,
       "Costing MAKE count must be 48")
assert(costing.count { |row| row["buy_vs_make_decision"] == "BUY_FINISHED" } == 4,
       "Costing BUY count must be 4")
assert(costing.all? { |row| row["verification_status"] == "MISSING_INPUT" },
       "Every costing row must remain MISSING_INPUT until accepted evidence exists")
assert(costing.all? { |row| row["calculation_status"] == "NOT_CALCULABLE_MISSING_EVIDENCE" },
       "Every costing row must remain not calculable while inputs are missing")
assert(costing.all? { |row| row["unit_cost_result_vnd"].to_s.empty? && row["gross_margin_amount_vnd"].to_s.empty? && row["gross_margin_percentage"].to_s.empty? },
       "No canonical unit-cost or margin result may be populated")
assert(make.all? { |row| row["recipe_approval_status"] == "MISSING_INPUT_NOT_OWNER_APPROVED" },
       "Every MAKE row must remain unapproved")
assert(buy.all? { |row| row["verification_status"] == "MISSING_INPUT" },
       "Every BUY row must remain MISSING_INPUT")

ce03 = CE03.read
section3 = ce03[/## 3\..*?(?=\n## 4\.)/m]
section4 = ce03[/## 4\..*?(?=\n## 5\.)/m]
section32 = ce03[/### 3\.2 .*?(?=\n### 3\.3)/m]
section42 = ce03[/### 4\.2 .*?(?=\n### 4\.3)/m]
section5 = ce03[/## 5\..*?(?=\n## 6\.)/m]

assert(section3 && section4 && section32 && section42 && section5,
       "CE-03 required sections 3, 3.2, 4, 4.2, and 5 must exist")

ballot_ids = section3.scan(/^\| `(CE03-[^`]+)` \|/).flatten
ballot_lines = section3.lines.grep(/^\| `CE03-/)
products = %w[CRO CHE BRO MUF]
control_patterns = section4.scan(/^\| `(CE03-[^`]+)`/).flatten
control_ids = control_patterns.flat_map { |pattern| expand_control_id(pattern) }

assert(ORIGINAL_CE03_BALLOT_IDS.length == 69 && ORIGINAL_CE03_BALLOT_IDS.uniq.length == 69,
       "Validator original CE-03 baseline must contain 69 unique IDs")
assert(DISCOVERY_BALLOT_IDS.length == 3 && DISCOVERY_BALLOT_IDS.uniq.length == 3,
       "Validator discovery baseline must contain exactly three unique IDs")
assert(PACKAGING_RECORDING_BALLOT_IDS.length == 3 && PACKAGING_RECORDING_BALLOT_IDS.uniq.length == 3,
       "Validator packaging-recording amendment must contain exactly three unique IDs")
assert(ballot_ids.length == 75 && ballot_ids.uniq.length == 75,
       "CE-03 §3 must contain exactly 75 unique stable ballot IDs")
assert((ORIGINAL_CE03_BALLOT_IDS - ballot_ids).empty?, "CE-03 is missing an original stable ballot ID")
expected_additions = DISCOVERY_BALLOT_IDS + PACKAGING_RECORDING_BALLOT_IDS
assert((ballot_ids - ORIGINAL_CE03_BALLOT_IDS).sort == expected_additions.sort,
       "CE-03 additions must be exactly the three approved discovery and three packaging-recording IDs")
assert(control_patterns.length == control_patterns.uniq.length, "CE-03 §4 contains a duplicate source control row")
assert(control_ids.length == 75 && control_ids.uniq.length == 75,
       "CE-03 §4 must expand to exactly 75 unique controls")
assert(control_ids.sort == ballot_ids.sort, "CE-03 §3 and §4 controls must have exact parity")
DISCOVERY_BALLOT_IDS.each do |id|
  assert(ballot_ids.count(id) == 1, "#{id} must have exactly one §3 entry")
  assert(control_ids.count(id) == 1, "#{id} must have exactly one §4 counterpart")
end
assert(ballot_lines.length == 75, "CE-03 §3 must contain exactly 75 ballot rows")
owner_deferred_buy_ids = %w[
  CE03-BUY-CRO-01 CE03-BUY-CHE-01 CE03-BUY-BRO-01 CE03-BUY-MUF-01
]
assert(ballot_lines.all? { |line| line.include?("`NOT_AUTHORIZED`") },
       "Every ballot must remain unauthorized")
owner_deferred_buy_ids.each do |id|
  line = ballot_lines.find { |candidate| candidate.start_with?("| `#{id}` |") }
  assert(line&.include?("`OWNER_DEFERRED_2026-12-02`"),
         "#{id} must record the exact 2026-12-02 Owner deferral")
end
pending_lines = ballot_lines.reject do |line|
  owner_deferred_buy_ids.any? { |id| line.start_with?("| `#{id}` |") }
end
assert(pending_lines.length == 71 && pending_lines.all? { |line| line.include?("`PENDING_OWNER_DECISION`") },
       "The other 71 ballots must remain pending")

discovery_control_rows = section42.lines.grep(/^\| `CE03-BUY-\{CRO,CHE,BRO\}-00D`/)
assert(discovery_control_rows.length == 1, "CE-03 §4.2 must contain exactly one three-Product discovery pattern row")
discovery_control = discovery_control_rows.first
assert(!control_ids.include?("CE03-BUY-MUF-00D"), "CE-03 must not contain a MUF discovery control")
assert(section32.include?("The four products remain independent") &&
       section32.include?("No Product ballot grants authority for another Product"),
       "CE-03 §3.2 must preserve Product independence")
assert(discovery_control.include?("exactly one individually named same-Product supplier") &&
       discovery_control.include?("one identifiable named representative"),
       "Each discovery control must require one named supplier and one named representative")
assert(%w[pool substitute affiliate intermediary additional].all? { |term| discovery_control.include?(term) },
       "Discovery controls must prohibit pools, substitution, affiliates, intermediaries, and additional suppliers")
assert(discovery_control.include?("maximum one initial request and one clarification") &&
       discovery_control.include?("stricter Owner cap"),
       "Discovery contact must be capped at one initial request and one clarification, or a stricter limit")
assert(discovery_control.include?("PRELIMINARY_DISCOVERY_MATERIAL — NOT_CE02_ACCEPTED — NOT_CANONICAL"),
       "Preliminary discovery material must remain quarantined from CE-02 acceptance and canonical data")
assert(discovery_control.include?("Packet may later be submitted only under separate CE-02 authority"),
       "Preliminary discovery material must use the normal separate CE-02 submission process")
assert(discovery_control.include?("`-00D` is optional and never a prerequisite for `-01`"),
       "Discovery controls must remain optional and must not gate -01")
assert(section5.include?("`ADMISSIBILITY_REVIEW_OPINION` and `TECHNICAL_QUALIFIED_CONCLUSION` are separately authorized and non-interchangeable"),
       "CE-03 §5 must keep the two qualified-opinion types distinct")
assert(section5.include?("REJECTED or QUARANTINED") &&
       section5.include?("no evidentiary edge to a TECHNICAL_QUALIFIED_CONCLUSION or CE03-BUY-P-01"),
       "Rejected or quarantined discovery material must not support a technical conclusion or -01")
assert(ce03.include?("never -03R"), "BUY purchase must not depend on quotation recording")
assert(ce03.include?("never -04R"), "BUY receiving must not depend on transaction recording")
assert(ce03.include?("CE03-PKG-01 source evidence -> separate CE-02 acquisition-evidence acceptance"),
       "PKG-01 evidence acceptance must be independent")
assert(ce03.include?("not a prerequisite for CE03-PKG-02"),
       "PKG-01 recording must not gate the fit test")

# Reproduce the explicit ballot-to-ballot dependency graph. Evidence-acceptance
# nodes external to the ballot inventory are intentionally omitted; recording
# ballots branch from their source activity and do not feed operational stages.
edges = []
%w[R04 R05].each do |track|
  chain = %W[CE03-#{track}-01 CE03-#{track}-01Q CE03-#{track}-01P CE03-#{track}-01R
             CE03-#{track}-02 CE03-#{track}-03 CE03-#{track}-04 CE03-#{track}-05]
  edges.concat(chain.each_cons(2).to_a)
  edges << ["CE03-#{track}-05", "CE03-#{track}-05R"]
end
products.each do |product|
  prefix = "CE03-BUY-#{product}"
  edges.concat([["#{prefix}-01", "#{prefix}-02"],
                ["#{prefix}-02", "#{prefix}-03"],
                ["#{prefix}-03", "#{prefix}-04"],
                ["#{prefix}-04", "#{prefix}-05"],
                ["#{prefix}-01", "#{prefix}-01R"],
                ["#{prefix}-03", "#{prefix}-03R"],
                ["#{prefix}-04", "#{prefix}-04R"],
                ["#{prefix}-05", "#{prefix}-05R"]])
end
edges.concat([["CE03-PKG-01", "CE03-PKG-02"], ["CE03-PKG-02", "CE03-PKG-03"]])
edges.concat([["CE03-PKG-01", "CE03-PKG-01R"],
              ["CE03-PKG-02", "CE03-PKG-02R"],
              ["CE03-PKG-03", "CE03-PKG-03R"]])

DISCOVERY_BALLOT_IDS.each do |id|
  assert(edges.none? { |from, to| from == id || to == id },
         "#{id} must not become a ballot dependency or prerequisite for -01")
end

adjacency = Hash.new { |hash, key| hash[key] = [] }
edges.each do |from, to|
  assert(ballot_ids.include?(from) && ballot_ids.include?(to), "Dependency references an unknown ballot")
  adjacency[from] << to
end
visiting = {}
visited = {}
visit = lambda do |node|
  raise ValidationFailure, "CE-03 ballot dependency cycle detected at #{node}" if visiting[node]
  return if visited[node]

  visiting[node] = true
  adjacency[node].each { |child| visit.call(child) }
  visiting.delete(node)
  visited[node] = true
end
ballot_ids.each { |id| visit.call(id) }

# Synthetic formula tests. These values are intentionally artificial.
synthetic_cost = unit_cost(component_costs: [120.0, 80.0], packaging_cost: 20.0,
                           direct_purchase_costs: 30.0, saleable_portions: 5.0)
assert((synthetic_cost - 50.0).abs < 0.000001, "Synthetic unit-cost formula failed")
synthetic_amount, synthetic_rate = gross_margin(selling_price: 100.0, complete_unit_cost: synthetic_cost)
assert((synthetic_amount - 50.0).abs < 0.000001, "Synthetic gross-profit formula failed")
assert((synthetic_rate - 0.5).abs < 0.000001, "Synthetic gross-margin formula failed")

begin
  unit_cost(component_costs: [1], packaging_cost: 0, direct_purchase_costs: 0, saleable_portions: 0)
  raise ValidationFailure, "Zero saleable portions were not rejected"
rescue ValidationFailure => error
  raise unless error.message == "saleable_portions must be greater than zero"
end

begin
  unit_cost(component_costs: [nil], packaging_cost: 0, direct_purchase_costs: 0, saleable_portions: 1)
  raise ValidationFailure, "Missing component input was not rejected"
rescue ValidationFailure => error
  raise unless error.message == "component_costs[0] must be numeric"
end

begin
  gross_margin(selling_price: 0, complete_unit_cost: 1)
  raise ValidationFailure, "Zero selling price was not rejected"
rescue ValidationFailure => error
  raise unless error.message == "selling_price must be greater than zero"
end

audit = AfterFour::CommercialValidation::CommercialProgramAudit.new(root: ROOT).call
puts "PASS: commercial baseline, CE-03 controls, synthetic costing tests, and exact cross-artifact audit"
puts "METRICS: #{audit.metrics.map { |key, value| "#{key}=#{value}" }.join(' ')}"
