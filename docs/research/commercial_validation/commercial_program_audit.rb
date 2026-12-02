# frozen_string_literal: true

# Read-only, fail-closed integrity audit for Commercial Workstream 03.
#
# The module owns cross-artifact validation behind one interface: #call. It
# never writes a canonical artifact, accepts evidence, or upgrades a missing
# input to a commercial fact.

require "csv"
require "date"
require "digest"
require "pathname"

module AfterFour
  module CommercialValidation
    class ProgramAuditFailure < StandardError; end

    ProgramAuditResult = Data.define(:metrics, :artifact_digests)

    class CommercialProgramAudit
      FILES = {
        pricing_specification: "docs/architecture/after_four_real_menu_pricing_specification.md",
        buy_make: "docs/architecture/after_four_commercial_v1_buy_vs_make_owner_input.csv",
        make: "docs/architecture/after_four_commercial_v1_make_recipe_bom_input.csv",
        buy: "docs/architecture/after_four_commercial_v1_buy_finished_procurement_input.csv",
        costing: "docs/architecture/after_four_commercial_v1_costing_input.csv",
        readiness: "docs/research/AFTER_FOUR_COMMERCIAL_52_COMBINATION_COSTING_READINESS_MATRIX.csv",
        evidence_inventory: "docs/research/after_four_comprehensive_evidence_register.csv",
        evidence_intake: "docs/research/AFTER_FOUR_COMMERCIAL_EVIDENCE_INTAKE_REGISTER.csv",
        dependency_closure: "docs/research/AFTER_FOUR_COMMERCIAL_EXTERNAL_DEPENDENCY_CLOSURE_REGISTER.csv",
        trial_checklist: "docs/research/AFTER_FOUR_COMMERCIAL_R04_R05_TRIAL_EVIDENCE_CHECKLIST.csv",
        packaging_specification: "docs/research/AFTER_FOUR_COMMERCIAL_PACKAGING_SPECIFICATION_REGISTER.csv",
        packaging_components: "docs/research/AFTER_FOUR_COMMERCIAL_PACKAGING_COMPONENT_REGISTER.csv",
        buy_specification: "docs/research/AFTER_FOUR_COMMERCIAL_BUY_PRODUCT_SPECIFICATION_REGISTER.csv",
        delegated_decisions: "docs/research/AFTER_FOUR_COMMERCIAL_DELEGATED_DECISION_REGISTER.csv",
        make_candidates: "docs/research/AFTER_FOUR_COMMERCIAL_MAKE_CANDIDATE_RECIPE_REGISTER.csv",
        make_yield_scenarios: "docs/research/AFTER_FOUR_COMMERCIAL_MAKE_YIELD_WASTE_SCENARIO_REGISTER.csv",
        unit_conversions: "docs/research/AFTER_FOUR_COMMERCIAL_UNIT_CONVERSION_REGISTER.csv",
        ingredient_requirements: "docs/research/AFTER_FOUR_COMMERCIAL_INGREDIENT_MASTER_REQUIREMENTS_REGISTER.csv",
        ingredient_market_evidence: "docs/research/AFTER_FOUR_COMMERCIAL_INGREDIENT_PUBLIC_MARKET_EVIDENCE_REGISTER.csv",
        ingredient_scenarios: "docs/research/AFTER_FOUR_COMMERCIAL_INGREDIENT_PUBLIC_SCENARIO_REGISTER.csv",
        ingredient_supplier_research: "docs/research/after_four_commercial_v1_external_ingredient_supplier_research.md",
        make_shared_components: "docs/research/AFTER_FOUR_COMMERCIAL_MAKE_SHARED_COMPONENT_READINESS_REGISTER.csv",
        make_validation_plans: "docs/research/AFTER_FOUR_COMMERCIAL_MAKE_48_VALIDATION_PLAN_REGISTER.csv",
        make_component_candidates: "docs/research/AFTER_FOUR_COMMERCIAL_MAKE_SHARED_COMPONENT_CANDIDATE_REGISTER.csv",
        make_validation_program: "docs/research/AFTER_FOUR_COMMERCIAL_MAKE_48_VALIDATION_PROGRAM.md",
        management_reporting_policy: "docs/research/AFTER_FOUR_COMMERCIAL_MANAGEMENT_REPORTING_POLICY.md",
        operational_control_policy: "docs/research/AFTER_FOUR_COMMERCIAL_OPERATIONAL_CONTROL_POLICY.md",
        professional_review_dossiers: "docs/research/AFTER_FOUR_COMMERCIAL_PROFESSIONAL_REVIEW_DOSSIERS.md",
        independent_review_index: "docs/research/AFTER_FOUR_COMMERCIAL_INDEPENDENT_REVIEW_EVIDENCE_INDEX.csv",
        campaign_task_ledger: "docs/research/AFTER_FOUR_COMMERCIAL_SEVEN_WORKSTREAM_CAMPAIGN_TASK_LEDGER.csv",
        owner_decision_register: "docs/research/AFTER_FOUR_COMMERCIAL_FIVE_OWNER_DECISION_REGISTER.csv",
        owner_decision_dossiers: "docs/research/AFTER_FOUR_COMMERCIAL_FIVE_OWNER_DECISION_DOSSIERS.md",
        minimal_packaging_specification: "docs/research/AFTER_FOUR_COMMERCIAL_MINIMAL_FUNCTIONAL_PACKAGING_SPECIFICATION.md",
        full_packaging_specification: "docs/research/AFTER_FOUR_COMMERCIAL_FULL_PACKAGING_SPECIFICATION_FOUNDATION.md",
        make_ingredient_foundation: "docs/research/AFTER_FOUR_COMMERCIAL_MAKE_AND_INGREDIENT_FOUNDATION.md",
        owner_decision_packet: "docs/research/AFTER_FOUR_COMMERCIAL_OWNER_DECISION_CLOSURE_AND_EVIDENCE_INTAKE_PACKET.md",
        executive_report: "docs/research/AFTER_FOUR_COMMERCIAL_PROGRAM_EXECUTIVE_REPORT.md",
        execution_manifest: "docs/research/AFTER_FOUR_COMMERCIAL_WORKSTREAM_03_EXECUTION_MANIFEST.md",
        primary_source_inventory: "docs/research/AFTER_FOUR_COMMERCIAL_PROGRAM_PRIMARY_SOURCE_INVENTORY.md",
        dependency_closure_plan: "docs/research/AFTER_FOUR_COMMERCIAL_EXTERNAL_DEPENDENCY_CLOSURE_PLAN.md",
        owner_baseline: "docs/architecture/after_four_owner_decision_baseline.md",
        milestone_workbook: "docs/architecture/after_four_milestone_a_evidence_intake_workbook.md",
        workstream_register: "docs/architecture/after_four_workstream_register.md",
        project_status_register: "docs/architecture/after_four_project_status_and_milestone_register.md",
        core_od04_paper: "docs/research/AFTER_FOUR_COMMERCIAL_CORE_OD_04_DECISION_PAPER.md",
        gap_report: "docs/research/after_four_milestone_a_comprehensive_evidence_and_decision_gap_report.md",
        ce03: "docs/research/AFTER_FOUR_COMMERCIAL_CE03_OWNER_AUTHORIZATION_BALLOT_REGISTER.md"
      }.freeze

      BUY_MAKE_DECISION_HEADER =
        "buy_vs_make_decision_(BUY_FINISHED|MAKE_IN_HOUSE|DEFERRED)"

      SCHEMAS = {
        buy_make: %w[
          menu_group product approved_costing_variants external_candidate_source_ids
          external_candidate_evidence_classification external_evidence_boundary
          buy_vs_make_decision_(BUY_FINISHED|MAKE_IN_HOUSE|DEFERRED)
          owner_decision_status owner_decision_date owner_decision_evidence_reference
          buy_finished_product_specification buy_supplier_candidate
          buy_accepted_quotation_reference buy_purchase_quantity buy_purchase_unit
          buy_unit_conversion buy_delivery_landed_cost_evidence
          make_approved_recipe_reference
          make_ingredient_specification_and_approved_substitutes
          make_quantity_and_unit_by_approved_variant
          make_preparation_yield_by_approved_variant make_waste_remake_assumptions
          make_dine_in_packaging_allocation make_takeaway_packaging_allocation
          outstanding_questions_and_missing_evidence
        ],
        make: %w[
          menu_group product approved_variant proposed_selling_price_vnd
          buy_vs_make_decision required_measurement_status test_run_reference
          measurement_line_reference ingredient_measurement_status
          yield_measurement_status waste_measurement_status
          dine_in_packaging_measurement_status takeaway_packaging_measurement_status
          shared_preparation_component ingredient_identity_and_specification
          approved_substitute supplier_or_brand purchase_unit preparation_unit
          conversion_requirement gross_input_quantity usable_quantity
          actual_quantity_consumed_per_batch batch_output number_of_saleable_portions
          portion_quantity_for_variant preparation_loss_or_waste measured_loss_reason
          dine_in_packaging_components_and_quantities
          takeaway_packaging_components_and_quantities measurement_date
          operator_or_observer evidence_or_source_reference
          notes_and_unresolved_discrepancies recipe_approval_status
          external_candidate_source_ids external_evidence_boundary missing_evidence
          next_action
        ],
        buy: %w[
          menu_group product approved_costing_variant proposed_selling_price_vnd
          channel_scope price_scope buy_vs_make_decision owner_decision_status
          owner_decision_date owner_decision_evidence_reference
          finished_product_specification accepted_flavor_and_formulation_identity
          accepted_physical_size_or_weight accepted_saleable_portion_definition
          public_listing_product_identity brand_or_manufacturer
          public_listing_seller_or_provider supplier_identity purchase_quantity
          purchase_unit packaging_configuration condition_on_receipt pack_size
          unit_conversion quantity_received number_of_saleable_portions
          supplier_evidence_classification public_listed_price currency
          public_price_evidence_date public_price_source_url public_wholesale_evidence
          accepted_quotation_reference quoted_unit_purchase_price
          actual_unit_purchase_price freight_and_other_direct_purchase_costs
          delivery_to_first_branch_evidence delivery_location minimum_order_quantity
          source_vat_tax_evidence quotation_date quotation_valid_until
          storage_handling_constraints handling_and_preparation_instructions
          defect_or_rejection_criteria lot_batch_expiry_traceability_evidence shelf_life
          required_remaining_shelf_life_on_receipt
          actual_measured_loss_or_unsaleable_quantity unsaleable_quantity_reason
          acceptance_specification_status actual_purchase_transaction_reference
          evidence_quality non_procurement_context_source_ids
          non_procurement_evidence_boundary verification_status
          receiving_acceptance_status receiving_acceptance_evidence_reference
          outstanding_questions
        ],
        costing: %w[
          product approved_variant proposed_selling_price_vnd channel_scope price_scope
          buy_vs_make_decision bom_line_number direct_cost_classification
          ingredient_identity_and_specification approved_substitute supplier brand
          purchase_quantity purchase_unit package_quantity preparation_quantity
          preparation_unit unit_conversion evidence_reference quoted_price
          quoted_price_evidence_type quoted_price_source_reference
          actual_invoiced_or_purchased_price actual_price_evidence_type
          actual_price_source_reference currency source_tax_information freight
          delivery_cost discount landed_cost_basis purchase_branch_or_location
          evidence_date quote_or_invoice_valid_until effective_from effective_to
          preparation_yield waste_quantity waste_unit waste_or_remake_evidence
          batch_output_quantity batch_allocation_method dine_in_packaging_identity
          dine_in_packaging_quantity dine_in_packaging_unit
          takeaway_packaging_identity takeaway_packaging_quantity
          takeaway_packaging_unit recipe_or_bom_evidence_status
          ingredient_cost_evidence_status packaging_cost_evidence_status
          yield_waste_evidence_status finished_product_purchase_cost_status
          unit_cost_result_vnd gross_margin_amount_vnd gross_margin_percentage
          gross_margin_calculation_basis public_candidate_evidence_references
          public_candidate_evidence_status remaining_evidence_classes
          future_calculation_eligibility next_concrete_action blocking_inputs
          calculation_status verification_status missing_input_notes
        ],
        readiness: %w[
          row product variant buy_make source_evidence_references
          source_evidence_status input_completeness missing_required_inputs
          verification_status calculation_status calculation_result
          unit_cost_result_vnd gross_margin_amount_vnd gross_margin_percentage
          unresolved_dependency next_action campaign_state
          authoritative_input_reference rounding_policy_status
          external_action_status
        ],
        evidence_inventory: %w[
          evidence_id workstream domain subject claim_or_question classification
          source_title publisher source_location_or_url publication_or_access_date
          summary scope_and_limitations independence_or_conflict supports
          does_not_support next_action responsible_evidence_provider
          downstream_dependency blocking_scope
        ],
        evidence_intake: %w[
          evidence_id gap_id lane_id claim product variant channel branch
          run_or_transaction_reference evidence_class provider_or_attester
          provider_authority_basis event_date event_timezone received_date
          original_source_location sha256_digest original_or_normalized
          normalization_method version supersedes_evidence_id superseded_by_evidence_id
          limitations_unknowns_conflicts confidentiality_class reviewer review_date
          disposition disposition_reason canonical_destination_reference
          recording_ballot_id recording_status change_history_reference
        ],
        dependency_closure: %w[
          dependency_id dependency_group scope required_evidence acceptance_criteria
          responsible_party prerequisites current_authorization_status
          next_actionable_step internal_work_can_proceed_independently
          canonical_destination blocking_effect campaign_state internal_exit_criteria
          authoritative_package_reference external_action_status decision_authority
        ],
        trial_checklist: %w[
          check_id trial_id category required_evidence acceptance_criteria
          responsible_party product variant channel branch run_id campaign_state
          authorization_status evidence_reference result_status blocking_effect
        ],
        packaging_specification: %w[
          packaging_requirement_id costing_row product variant channel
          component_profile_id decision_id specification_status
          applicable_scope material_specification capacity_dimensions_tolerances
          compatibility_sealing_leakage_temperature food_contact_declaration_evidence
          storage_handling_evidence supplier_technical_evidence
          sample_inspection_acceptance cost_moq_wastage_conversion_evidence
          recipe_or_buy_dependency costing_dependency campaign_state
          authorization_status next_action
        ],
        packaging_components: %w[
          component_profile_id decision_id service_format channel applicable_products
          required_components per_sale_unit capacity_rule dimension_rule
          material_requirement performance_requirement temperature_contact_rule
          food_contact_evidence_requirement supplier_evidence_requirement
          purchase_pack_cost_requirement inspection_acceptance_criteria
          physical_validation_requirement change_control_rule specification_status
        ],
        buy_specification: %w[
          specification_id decision_id product costing_row service_format
          flavor_formulation_direction saleable_portion physical_specification_status
          receipt_condition_requirement storage_handling_requirement
          shelf_life_requirement allergen_cross_contact_requirement
          packaging_requirement_ids supplier_qualification_criteria
          quotation_landed_cost_requirement acceptance_criteria rejection_criteria
          classification evidence_references confidence limitations reversible
          downstream_status external_action_status
        ],
        delegated_decisions: %w[
          decision_id work_package scope decision_statement classification
          business_rationale evidence_and_sources alternatives_considered confidence
          assumptions_and_unresolved_limitations implementation_consequences reversible
          further_external_evidence_or_human_authorization_required decision_date
          relationship_to_history
        ],
        make_candidates: %w[
          candidate_recipe_id decision_id size_decision_id product variant candidate_version
          product_direction selected_source_track candidate_formula_and_units preparation_sequence
          target_serving_quantity target_serving_unit scaling_basis
          purchase_to_use_conversion_requirements expected_yield waste_assumption portioning
          storage_shelf_life_requirement dine_in_difference takeaway_difference
          approval_evidence_required decision_classification formula_classification confidence
          unresolved_limitations recipe_approval_status physical_validation_status external_action_status
        ],
        make_yield_scenarios: %w[
          yield_record_id decision_id product yield_basis measurement_method
          low_loss_percent base_loss_percent high_loss_percent scenario_scope
          scenario_classification cost_use_status required_evidence approval_status
        ],
        unit_conversions: %w[
          conversion_id from_unit to_unit conversion_rule evidence_requirement classification
          permitted_for_provisional_scenario permitted_for_verified_cost limitation
        ],
        ingredient_requirements: %w[
          ingredient_requirement_id ingredient_family selected_internal_form applicable_products
          specification_requirements canonical_recipe_unit purchase_unit_expectation
          conversion_requirements storage_requirement volatility public_market_reference_status
          source_references actual_supplier_evidence_status approved_substitute_rule classification limitations
        ],
        ingredient_market_evidence: %w[
          evidence_id ingredient_family candidate_identity package listed_price_text
          normalized_reference_text availability_note source_id source_url evidence_classification
          price_observed_date price_classification supplier_quote_status actual_purchase_status
          landed_cost_status geographic_limitation scenario_use_status
        ],
        ingredient_scenarios: %w[
          scenario_id comparable_group basis evidence_ids low_reference_vnd_per_unit
          base_reference_vnd_per_unit high_reference_vnd_per_unit unit selection_rule
          classification canonical_cost_use_status supplier_quote_status actual_purchase_status
          landed_cost_status limitations
        ],
        make_shared_components: %w[
          make_row product variant shared_ingredient_analysis_status
          reusable_subrecipe_analysis_status approved_shared_component_ids
          accepted_evidence_reference variant_isolation_rule campaign_state
          required_evidence next_action
        ],
        make_validation_plans: %w[
          validation_plan_id decision_id candidate_recipe_id product variant priority_rank
          priority_wave priority_rationale priority_factor_assessment validation_mode
          candidate_formula_reference parent_source_track shared_component_candidate_ids
          track_specific_run_requirement setup_run_rule
          minimum_conforming_runs sample_quantity_rule measurement_methods equipment_requirements
          input_evidence_required yield_waste_measurement portion_consistency
          preparation_time_capture temperature_storage_observation packaging_validation
          acceptance_criteria repeatability_criteria failed_run_handling recipe_revision_rule
          cost_recalculation_rule review_and_approval_gate campaign_state authorization_status
          actual_run_count accepted_run_count external_action_status
        ],
        make_component_candidates: %w[
          component_candidate_id decision_id component_name component_type candidate_products
          candidate_recipe_ids candidate_source_tracks candidate_preparation_definition
          batch_validation_requirement allocation_measurement_requirement
          hold_storage_evidence_requirement applicability_evidence_requirement explicit_exclusions
          reuse_scope classification approval_status approved_component_id external_action_status
        ],
        independent_review_index: %w[
          review_id index_item_id required_evidence authoritative_source current_state
          evidence_reference acceptance_criteria blocking_effect
        ],
        campaign_task_ledger: %w[
          task_id workstream task scope authoritative_artifact task_state
          verification_evidence external_completion_effect remaining_blocker next_action
        ],
        owner_decision_register: %w[
          decision_order decision_id canonical_scope canonical_product
          affected_costing_rows affected_costing_combinations decision_status
          recommended_option approved_outcome evidence_supporting_recommendation
          outstanding_owner_input exact_approval_wording approval_date
          approval_provenance_note implementation_status downstream_dependencies
          authorization_boundaries preparation_state
        ]
      }.transform_values(&:freeze).freeze

      EXPECTED_DEPENDENCY_IDS = %w[
        TRIAL-R04 TRIAL-R05 MAKE-48 BUY-CRO BUY-CHE BUY-BRO BUY-MUF
        PKG-ACQUISITION PKG-FIT PKG-COMMERCIAL QPI-CORE-OD-03
        QPI-CORE-OD-04 QPI-WS-C02-07 QPI-WS-C04-06 QPI-WS-C04-07
        QPI-WS-C04-08 QPI-WS-C04-09 QPI-WS-C04-10 QPI-WS-RPT-01
        IR-CP3-E03 IR-CP3-E04 ECON-52 MGMT-REPORTING-DATA
        OPS-CASH-ACTIVATION OPS-RECON-CORRECTION-ACTIVATION
        OPS-BANK-VERIFICATION-ACTIVATION OPS-REFUND-CANCELLATION-ACTIVATION
        OPS-DISCOUNT-EXCEPTION-ACTIVATION OPS-REPORT-ACCESS-DELIVERY-ACTIVATION
      ].freeze

      OWNER_DECISION_DEPENDENCY_IDS = %w[
        BUY-CRO BUY-CHE BUY-BRO BUY-MUF PKG-ACQUISITION
      ].freeze

      OPERATIONAL_ACTIVATION_DEPENDENCY_IDS = %w[
        OPS-CASH-ACTIVATION OPS-RECON-CORRECTION-ACTIVATION
        OPS-BANK-VERIFICATION-ACTIVATION OPS-REFUND-CANCELLATION-ACTIVATION
        OPS-DISCOUNT-EXCEPTION-ACTIVATION OPS-REPORT-ACCESS-DELIVERY-ACTIVATION
      ].freeze

      DEPENDENCY_DECISION_AUTHORITIES = {
        "TRIAL-R04" => "HUMAN_OWNER__CE03-R04-02_AND_CE03-R04-03; RECIPE_APPROVAL_AND_RECORDING_SEPARATE",
        "TRIAL-R05" => "HUMAN_OWNER__CE03-R05-02_AND_CE03-R05-03; RECIPE_APPROVAL_AND_RECORDING_SEPARATE",
        "MAKE-48" => "AF-COM-DEC-MAKE-001..024_AND_AF-COM-DEC-SIZE-01_INTERNAL_ONLY; " \
          "HUMAN_OWNER__EXACT_FUTURE_PHYSICAL_ACTIVITY_RECIPE_APPROVAL_AND_RECORDING_AUTHORITY",
        "BUY-CRO" => "AF-COM-DEC-BUY-CRO-01_INTERNAL_ONLY; " \
          "HUMAN_OWNER__CE03-BUY-CRO-02/03/04/05_AND_CE03-BUY-CRO-01R/03R/04R/05R",
        "BUY-CHE" => "AF-COM-DEC-BUY-CHE-01_INTERNAL_ONLY; " \
          "HUMAN_OWNER__CE03-BUY-CHE-02/03/04/05_AND_CE03-BUY-CHE-01R/03R/04R/05R",
        "BUY-BRO" => "AF-COM-DEC-BUY-BRO-01_INTERNAL_ONLY; " \
          "HUMAN_OWNER__CE03-BUY-BRO-02/03/04/05_AND_CE03-BUY-BRO-01R/03R/04R/05R",
        "BUY-MUF" => "AF-COM-DEC-BUY-MUF-01_INTERNAL_ONLY; " \
          "HUMAN_OWNER__CE03-BUY-MUF-02/03/04/05_AND_CE03-BUY-MUF-01R/03R/04R/05R",
        "PKG-ACQUISITION" => "AF-COM-DEC-PKG-01_INTERNAL_ONLY; HUMAN_OWNER__CE03-PKG-01_AND_CE03-PKG-01R",
        "PKG-FIT" => "AF-COM-DEC-PKG-01_INTERNAL_REQUIREMENTS_ONLY; HUMAN_OWNER__CE03-PKG-02_AND_CE03-PKG-02R",
        "PKG-COMMERCIAL" => "AF-COM-DEC-PKG-01_INTERNAL_REQUIREMENTS_ONLY; " \
          "HUMAN_OWNER__CE03-PKG-03_AND_CE03-PKG-03R",
        "QPI-CORE-OD-03" => "HUMAN_OWNER__EXPLICIT_SCOPE_EXPANSION_THEN_CE03-QPI-01",
        "QPI-CORE-OD-04" => "HUMAN_OWNER__EXPLICIT_SCOPE_EXPANSION_THEN_CE03-QPI-02",
        "QPI-WS-C02-07" => "AF-COM-DEC-PRF-01_PROVISIONAL_INTERNAL_ONLY; HUMAN_OWNER__CE03-QPI-03_AND_LATER_POLICY",
        "QPI-WS-C04-06" => "AF-COM-DEC-PRF-02_PROVISIONAL_INTERNAL_ONLY; HUMAN_OWNER__CE03-QPI-04_AND_LATER_POLICY",
        "QPI-WS-C04-07" => "AF-COM-DEC-PRF-03_PROVISIONAL_INTERNAL_ONLY; HUMAN_OWNER__CE03-QPI-05_AND_LATER_POLICY",
        "QPI-WS-C04-08" => "AF-COM-DEC-PRF-04_PROVISIONAL_INTERNAL_ONLY; HUMAN_OWNER__CE03-QPI-06_AND_LATER_POLICY",
        "QPI-WS-C04-09" => "AF-COM-DEC-PRF-05_PROVISIONAL_INTERNAL_ONLY; HUMAN_OWNER__CE03-QPI-07_AND_LATER_POLICY",
        "QPI-WS-C04-10" => "AF-COM-DEC-PRF-06_PROVISIONAL_INTERNAL_ONLY; HUMAN_OWNER__CE03-QPI-08_AND_LATER_POLICY",
        "QPI-WS-RPT-01" => "AF-COM-DEC-PRF-07_PROVISIONAL_INTERNAL_ONLY; HUMAN_OWNER__CE03-QPI-09_AND_LATER_POLICY",
        "IR-CP3-E03" => "HUMAN_OWNER__CE03-IR-E03",
        "IR-CP3-E04" => "HUMAN_OWNER__CE03-IR-E04",
        "ECON-52" => "AF-COM-DEC-RPT-04_INTERNAL_METHOD_ONLY; " \
          "HUMAN_OWNER__EVIDENCE_ACCEPTANCE_RECORDING_AND_RESULT_RELEASE",
        "MGMT-REPORTING-DATA" => "AF-COM-DEC-RPT-01..04_INTERNAL_MODEL_ONLY; " \
          "HUMAN_OWNER__RUNTIME_DATA_ACCESS_AND_REPORT_RELEASE",
        "OPS-CASH-ACTIVATION" => "AF-COM-DEC-OPS-01_INTERNAL_CONTROL_ONLY; " \
          "HUMAN_OWNER__CASH_CAPABILITY_ASSIGNMENT_AND_RUNTIME_ACTIVATION",
        "OPS-RECON-CORRECTION-ACTIVATION" => "AF-COM-DEC-OPS-02_INTERNAL_CONTROL_ONLY; " \
          "HUMAN_OWNER__DISPOSITION_CORRECTION_CAPABILITY_AND_RUNTIME_ACTIVATION",
        "OPS-BANK-VERIFICATION-ACTIVATION" => "AF-COM-DEC-OPS-03_INTERNAL_CONTROL_ONLY; " \
          "HUMAN_OWNER__BANK_METHOD_VERIFIER_CAPABILITY_AND_RUNTIME_ACTIVATION",
        "OPS-REFUND-CANCELLATION-ACTIVATION" => "AF-COM-DEC-OPS-04_INTERNAL_CONTROL_ONLY; " \
          "HUMAN_OWNER__REFUND_CANCELLATION_CORRECTION_CAPABILITY_AND_RUNTIME_ACTIVATION",
        "OPS-DISCOUNT-EXCEPTION-ACTIVATION" => "AF-COM-DEC-OPS-05_INTERNAL_CONTROL_ONLY; " \
          "HUMAN_OWNER__PROMOTION_DISCOUNT_POLICY_CAPABILITY_AND_RUNTIME_ACTIVATION",
        "OPS-REPORT-ACCESS-DELIVERY-ACTIVATION" => "AF-COM-DEC-OPS-06_INTERNAL_CONTROL_ONLY; " \
          "HUMAN_OWNER__REPORT_ACCESS_DELIVERY_RETENTION_CLOSE_CAPABILITY_AND_RUNTIME_ACTIVATION"
      }.freeze

      OWNER_DECISION_CANONICAL_PRODUCTS = {
        "BUY-CRO" => "Bánh croissant",
        "BUY-CHE" => "Cheesecake",
        "BUY-BRO" => "Brownie chocolate",
        "BUY-MUF" => "Muffin",
        "PKG-ACQUISITION" => "ALL_28_PRODUCTS"
      }.freeze

      OWNER_DECISION_COSTING_ROWS = {
        "BUY-CRO" => "47",
        "BUY-CHE" => "48",
        "BUY-BRO" => "49",
        "BUY-MUF" => "50",
        "PKG-ACQUISITION" => "1-52"
      }.freeze

      OWNER_DECISION_APPROVED_OUTCOMES = {
        "BUY-CRO" => "DEFER_SPECIFICATION",
        "BUY-CHE" => "DEFER_SPECIFICATION",
        "BUY-BRO" => "DEFER_SPECIFICATION",
        "BUY-MUF" => "DEFER_SPECIFICATION",
        "PKG-ACQUISITION" => "PREPARE_MINIMAL_FUNCTIONAL_SPECIFICATION_ONLY"
      }.freeze

      OWNER_DECISION_APPROVED_STATUSES = {
        "BUY-CRO" => "OWNER_APPROVED_DEFERRED_SPECIFICATION",
        "BUY-CHE" => "OWNER_APPROVED_DEFERRED_SPECIFICATION",
        "BUY-BRO" => "OWNER_APPROVED_DEFERRED_SPECIFICATION",
        "BUY-MUF" => "OWNER_APPROVED_DEFERRED_SPECIFICATION",
        "PKG-ACQUISITION" => "OWNER_APPROVED_INTERNAL_SPECIFICATION_PREPARATION_ONLY"
      }.freeze

      OWNER_DECISION_IMPLEMENTATION_STATUSES = {
        "BUY-CRO" => "DEFERRED_NO_SPECIFICATION_IMPLEMENTATION",
        "BUY-CHE" => "DEFERRED_NO_SPECIFICATION_IMPLEMENTATION",
        "BUY-BRO" => "DEFERRED_NO_SPECIFICATION_IMPLEMENTATION",
        "BUY-MUF" => "DEFERRED_NO_SPECIFICATION_IMPLEMENTATION",
        "PKG-ACQUISITION" => "INTERNAL_SPECIFICATION_PREPARED_NOT_APPROVED_OR_VALIDATED"
      }.freeze

      OWNER_APPROVAL_PROVENANCE_NOTE =
        "Owner explicit instruction dated 2026-12-02 containing the exact approval wording; " \
        "no identity signature approval channel or separate evidence reference recorded."

      OWNER_DECISION_DOSSIER_LABELS = [
        "Current status",
        "Affected products",
        "Affected costing combinations",
        "Existing verified evidence",
        "Missing evidence",
        "Technical requirements",
        "Options considered",
        "Recommended option",
        "Why this is recommended",
        "Trade-offs and risks",
        "Operational consequences",
        "Costing consequences",
        "Owner input still required",
        "Exact approval statement",
        "What becomes authorized after approval",
        "What remains unauthorized after approval"
      ].freeze

      OWNER_DECISION_CONTROLS = {
        "BUY-CRO" => "CE03-BUY-CRO-01",
        "BUY-CHE" => "CE03-BUY-CHE-01",
        "BUY-BRO" => "CE03-BUY-BRO-01",
        "BUY-MUF" => "CE03-BUY-MUF-01",
        "PKG-ACQUISITION" => "CE03-PKG-01"
      }.freeze

      OWNER_DECISION_RECORD_LABELS = [
        "1. **Question:**",
        "2. **Why Owner-reserved:**",
        "3. **Current evidence/provenance:**",
        "4. **Unknown:**",
        "5. **Options:**",
        "6. **Consequences/risks:**",
        "7. **Recommendation:**",
        "8. **Downstream dependencies:**",
        "9. **Separate CE-03 authorization:**",
        "10. **Exact response wording:**"
      ].freeze

      BUY_RESPONSE_FIELDS = [
        "Decision:",
        "CE-03 decision control:",
        "Outcome:",
        "Decision date:",
        "Specification version:",
        "Flavor/formulation identity:",
        "Physical size/weight:",
        "Saleable portion definition:",
        "Receipt condition:",
        "Storage conditions:",
        "Shelf life and minimum remaining shelf life on receipt:",
        "Handling/preparation instructions:",
        "Ingredient/allergen/cross-contact constraints:",
        "Defect/rejection criteria:",
        "Permitted substitution/equivalence:",
        "Conditions/unknowns:",
        "Provenance:",
        "Boundary:"
      ].freeze

      PACKAGING_RESPONSE_FIELDS = [
        "Decision:",
        "Outcome:",
        "Decision date:",
        "Product / Variant / channel:",
        "Packaging roles and component count:",
        "Capacity / usable fill / headspace:",
        "Material / grade / layers / coating / ink / adhesive boundary:",
        "Dimensions and tolerances:",
        "Temperature / contact time / food characteristics:",
        "Closure / sealing / leakage / handling requirements:",
        "Single-use / reuse boundary:",
        "Storage / traceability / rejection requirements:",
        "Required declaration / technical / test evidence:",
        "Candidate SKU:",
        "Conditions/unknowns:",
        "Provenance:",
        "Boundary:"
      ].freeze

      CORE_OD_04_RESPONSE_FIELDS = [
        "Decision:",
        "Readiness:",
        "Outcome:",
        "Decision date:",
        "Accepted QPI-01 conclusion reference and digest:",
        "Accepted QPI-02 conclusion reference and digest:",
        "Applicable entity / tax / invoice / Product-channel facts:",
        "Stored scale by input, intermediate and result:",
        "Rounding mode and tie rule by boundary:",
        "Tax / discount / fee calculation sequence:",
        "Aggregation boundary:",
        "Residual allocation and stable tie-breaker:",
        "Negative / return handling:",
        "Display / payable / invoice / accounting / costing / publication values:",
        "Correction / Refund replay:",
        "Effective date and timezone:",
        "Historical-version treatment:",
        "Independent reproduction gate:",
        "Publication gate:",
        "Conditions:",
        "Provenance:",
        "Boundary:"
      ].freeze

      EXPECTED_DEPENDENCY_GROUP_COUNTS = {
        "R04_R05_TRIALS" => 2,
        "MAKE_RECIPE_BOM" => 1,
        "BUY_PROCUREMENT" => 4,
        "PACKAGING_EVIDENCE" => 3,
        "QUALIFIED_PROFESSIONAL_CONCLUSIONS" => 7,
        "OUT_OF_CURRENT_SCOPE" => 2,
        "INDEPENDENT_REVIEWS" => 2,
        "UNIT_ECONOMICS" => 1,
        "MANAGEMENT_REPORTING_DATA_INPUTS" => 1,
        "OPERATIONAL_CONTROL_ACTIVATION" => 6
      }.freeze

      DEPENDENCY_AUTHORIZATION_STATUSES = %w[
        NOT_AUTHORIZED_PENDING_OWNER_DECISION BLOCKED_MISSING_ACCEPTED_EVIDENCE
        NOT_APPLICABLE_CURRENT_SCOPE NOT_AUTHORIZED_OWNER_DEFERRED_SPECIFICATION
        INTERNAL_SPECIFICATION_PREPARATION_APPROVED__ACQUISITION_NOT_AUTHORIZED
        INTERNAL_SPECIFICATION_DECIDED__EXTERNAL_ACTION_NOT_AUTHORIZED
        INTERNAL_SPECIFICATION_COMPLETE__ACQUISITION_NOT_AUTHORIZED
      ].freeze

      EXPECTED_DEPENDENCY_CAMPAIGN_STATES = {
        "TRIAL-R04" => "BLOCKED_EXTERNAL_EVIDENCE",
        "TRIAL-R05" => "BLOCKED_EXTERNAL_EVIDENCE",
        "MAKE-48" => "BLOCKED_EXTERNAL_EVIDENCE",
        "BUY-CRO" => "BLOCKED_OWNER_DECISION",
        "BUY-CHE" => "BLOCKED_OWNER_DECISION",
        "BUY-BRO" => "BLOCKED_OWNER_DECISION",
        "BUY-MUF" => "BLOCKED_OWNER_DECISION",
        "PKG-ACQUISITION" => "BLOCKED_OWNER_DECISION",
        "PKG-FIT" => "BLOCKED_EXTERNAL_EVIDENCE",
        "PKG-COMMERCIAL" => "BLOCKED_EXTERNAL_EVIDENCE",
        "QPI-CORE-OD-03" => "OUT_OF_CURRENT_SCOPE",
        "QPI-CORE-OD-04" => "OUT_OF_CURRENT_SCOPE",
        "QPI-WS-C02-07" => "BLOCKED_PROFESSIONAL_REVIEW",
        "QPI-WS-C04-06" => "BLOCKED_PROFESSIONAL_REVIEW",
        "QPI-WS-C04-07" => "BLOCKED_PROFESSIONAL_REVIEW",
        "QPI-WS-C04-08" => "BLOCKED_PROFESSIONAL_REVIEW",
        "QPI-WS-C04-09" => "BLOCKED_PROFESSIONAL_REVIEW",
        "QPI-WS-C04-10" => "BLOCKED_PROFESSIONAL_REVIEW",
        "QPI-WS-RPT-01" => "BLOCKED_PROFESSIONAL_REVIEW",
        "IR-CP3-E03" => "BLOCKED_EXTERNAL_EVIDENCE",
        "IR-CP3-E04" => "BLOCKED_EXTERNAL_EVIDENCE",
        "ECON-52" => "BLOCKED_EXTERNAL_EVIDENCE",
        "MGMT-REPORTING-DATA" => "BLOCKED_EXTERNAL_EVIDENCE",
        "OPS-CASH-ACTIVATION" => "BLOCKED_OWNER_DECISION",
        "OPS-RECON-CORRECTION-ACTIVATION" => "BLOCKED_OWNER_DECISION",
        "OPS-BANK-VERIFICATION-ACTIVATION" => "BLOCKED_OWNER_DECISION",
        "OPS-REFUND-CANCELLATION-ACTIVATION" => "BLOCKED_OWNER_DECISION",
        "OPS-DISCOUNT-EXCEPTION-ACTIVATION" => "BLOCKED_OWNER_DECISION",
        "OPS-REPORT-ACCESS-DELIVERY-ACTIVATION" => "BLOCKED_OWNER_DECISION"
      }.freeze

      PACKAGING_MISSING_EVIDENCE_FIELDS = %w[
        food_contact_declaration_evidence storage_handling_evidence
        supplier_technical_evidence cost_moq_wastage_conversion_evidence
      ].freeze
      PACKAGING_SPECIFICATION_EXACT_VALUES = {
        "decision_id" => "AF-COM-DEC-PKG-01",
        "specification_status" =>
          "OWNER_DELEGATED_INTERNAL_SPECIFICATION__REQUIRES_PHYSICAL_VALIDATION",
        "material_specification" =>
          "INTERNAL_FUNCTIONAL_REQUIREMENT_RECORDED__EXACT_ITEM_MATERIAL_AND_GRADE_REQUIRE_SUPPLIER_EVIDENCE",
        "capacity_dimensions_tolerances" =>
          "DERIVE_FROM_APPROVED_SERVING_OUTPUT_AND_VALIDATED_HEADSPACE_AND_FIT__NO_NUMERIC_DIMENSION_ASSUMED",
        "compatibility_sealing_leakage_temperature" =>
          "PROFILE_REQUIREMENTS_RECORDED__REQUIRES_EXACT_ITEM_PHYSICAL_VALIDATION",
        "sample_inspection_acceptance" => "NOT_PERFORMED_NOT_AUTHORIZED",
        "campaign_state" => "INTERNAL_SPECIFICATION_COMPLETE_EXTERNAL_EVIDENCE_REQUIRED",
        "authorization_status" =>
          "OWNER_DELEGATED_INTERNAL_SPECIFICATION__NO_ACQUISITION_OR_TEST_AUTHORITY"
      }.freeze

      DELEGATED_DECISION_IDS = (
        %w[
          AF-COM-DEC-BUY-CRO-01 AF-COM-DEC-BUY-CHE-01 AF-COM-DEC-BUY-BRO-01
          AF-COM-DEC-BUY-MUF-01 AF-COM-DEC-PKG-01 AF-COM-DEC-SIZE-01
        ] +
        (1..24).map { |index| format("AF-COM-DEC-MAKE-%03d", index) } +
        %w[
          AF-COM-DEC-ING-01 AF-COM-DEC-VAL-01 AF-COM-DEC-VAL-02 AF-COM-DEC-VAL-03
          AF-COM-DEC-RPT-01 AF-COM-DEC-RPT-02 AF-COM-DEC-RPT-03 AF-COM-DEC-RPT-04
          AF-COM-DEC-OPS-01 AF-COM-DEC-OPS-02 AF-COM-DEC-OPS-03
          AF-COM-DEC-OPS-04 AF-COM-DEC-OPS-05 AF-COM-DEC-OPS-06
          AF-COM-DEC-PRF-01 AF-COM-DEC-PRF-02 AF-COM-DEC-PRF-03
          AF-COM-DEC-PRF-04 AF-COM-DEC-PRF-05 AF-COM-DEC-PRF-06
          AF-COM-DEC-PRF-07 AF-COM-DEC-REC-01
        ]
      ).freeze
      DELEGATED_DECISION_CONTENT_SHA256 =
        "305943bd0f3824e3c1b46ebf4a5ebecf86187ac3cc5e44f5eb870b49977aa257"
      DEPENDENCY_CLOSURE_CONTENT_SHA256 =
        "5bb4a32c48476e7b16c047923f74f8b745a5aee69892e0c0efe4d5ab46b930c1"
      PR_177_MERGE_SHA = "107d7d6097c27580def51dd39d636ed1b975863c"
      PR_178_MERGE_SHA = "2b94f14c297d2670d5e2e27f7919776657fc8075"
      MAKE_SINGLE_TARGETS = {
        "Cà phê đen" => [ "360", "ml" ],
        "Cà phê sữa" => [ "360", "ml" ],
        "Bạc xỉu" => [ "360", "ml" ],
        "Cà phê muối" => [ "360", "ml" ],
        "Cà phê dừa" => [ "360", "ml" ],
        "Latte" => [ "360", "ml" ],
        "Cà phê dừa đá xay" => [ "500", "ml" ],
        "Matcha latte" => [ "360", "ml" ],
        "Cacao sữa" => [ "360", "ml" ],
        "Sữa chua trái cây" => [ "300", "g" ],
        "Sandwich jambon phô mai" => [ "1", "item" ],
        "Khoai tây chiên" => [ "75", "g_finished" ]
      }.freeze
      MAKE_SIZE_TARGETS = {
        "S" => [ "360", "ml" ],
        "M" => [ "500", "ml" ],
        "L" => [ "700", "ml" ]
      }.freeze
      MAKE_CANDIDATE_CLAIM_FIELDS = %w[
        candidate_recipe_id decision_id product variant product_direction selected_source_track
        candidate_formula_and_units preparation_sequence
      ].freeze
      MAKE_CANDIDATE_CLAIMS_SHA256 =
        "acab253a78c2bca434db3d51b922e5488e944f908d32a809f96c65736b5a1973"
      MAKE_CANDIDATE_CONTENT_SHA256 =
        "9b9ffe02e40015876d3bc376e3a5cf1645cee100185049fc4852818c5b7a6418"
      MAKE_YIELD_SCENARIO_CONTENT_SHA256 =
        "f255dc6e9bff524fe079f01b2ee32f9e7561c7f8b3801be510b92a1b83e5517c"
      INGREDIENT_REQUIREMENT_CONTENT_SHA256 =
        "3aa0814e1cf02406fc59fa343b7d9ec3c062dd0e62f56b9fb698e92119e140ca"
      INGREDIENT_MARKET_CONTENT_SHA256 =
        "eb7f1b61be148f629332067ede82163be1e9432111ebd44ebaab565e02895551"
      INGREDIENT_SCENARIO_CONTENT_SHA256 =
        "d44e5be16b5cfcaeb6ebf3f8c8c5997eb7bd9a8b5c789ca93e8cd44e28a78c5e"
      MAKE_VALIDATION_PLAN_CONTENT_SHA256 =
        "24737226e6123797176225a3a484960a9a4c1a888450eae79712afbebf63114d"
      MAKE_COMPONENT_CANDIDATE_CONTENT_SHA256 =
        "4b5ae867ada902c7b98f14656dc8526d2fbedfe0c419d201c719c7b75bf38cdc"
      MAKE_VALIDATION_WAVE_RANGES = {
        "WAVE_1_SIGNATURE_AND_MEASUREMENT_ANCHORS" => (1..8),
        "WAVE_2_BASE_PROCESS_AND_MEDIUM_SIZE_COVERAGE" => (9..26),
        "WAVE_3_SMALL_SIZE_AND_HIGH_VARIABILITY_COVERAGE" => (27..39),
        "WAVE_4_LARGE_SIZE_COMPLETION" => (40..48)
      }.freeze
      MAKE_VALIDATION_PRIORITY_FACTORS = %w[
        MENU_IMPORTANCE INGREDIENT_OVERLAP PREPARATION_COMPLEXITY COST_SENSITIVITY
        PACKAGING_DEPENDENCY OPERATIONAL_RISK VARIANT
      ].freeze
      MAKE_BATCH_ALLOCATION_COUNTS = {
        [ "Nước chanh", "S" ] => 3,
        [ "Nước chanh", "M" ] => 2,
        [ "Nước chanh", "L" ] => 1,
        [ "Sữa chua trái cây", "Một cỡ" ] => 3
      }.freeze
      MAKE_SOURCE_UNIT_TOOL_REQUIREMENTS = {
        /\boz\b/ => "source-unit 0.5-6 oz volume measure <=0.25 oz",
        /\b(?:tbsp|tsp)\b/ => "source-unit tbsp/tsp measures",
        /\bcups?\b/ => "source-unit cup measures",
        /°F/ => "dual-display 32-212°F and 0-100 C thermometer with <=1°F and <=1 C resolution"
      }.freeze
      UNIT_CONVERSION_CLAIM_FIELDS = %w[
        conversion_id from_unit to_unit conversion_rule evidence_requirement classification
        permitted_for_provisional_scenario permitted_for_verified_cost limitation
      ].freeze
      UNIT_CONVERSION_CLAIMS_SHA256 =
        "b4d5e4b365667136ef1193df00630f7834e548b1c1da9f5948556fd143ab8edc"
      INGREDIENT_SCENARIO_CONTRACTS = {
        "ING-SCN-001" => [
          "ING-MKT-028|ING-MKT-029|ING-MKT-030|ING-MKT-031", "120", "160", "170", "VND/g",
          "Observed min; lower middle; max; duplicate 170 retained in evidence but not duplicated as a scenario point"
        ],
        "ING-SCN-002" => [
          "ING-MKT-034|ING-MKT-035", "340", "490", "640", "VND/g",
          "Observed min and max; arithmetic midpoint is explicitly modeled rather than observed"
        ],
        "ING-SCN-003" => [
          "ING-MKT-036", "320", "336", "352", "VND/g",
          "Observed sale and regular bounds; arithmetic midpoint is explicitly modeled rather than observed"
        ],
        "ING-SCN-004" => [
          "ING-MKT-004|ING-MKT-005|ING-MKT-020|ING-MKT-021|ING-MKT-022|ING-MKT-023|" \
            "ING-MKT-024|ING-MKT-025|ING-MKT-026|ING-MKT-027",
          "140.528", "260", "286", "VND/ml",
          "Observed LongBeach low; DaVinci middle; Torani high; excludes concentrate/jam/puree"
        ],
        "ING-SCN-005" => [
          "ING-MKT-007|ING-MKT-011|ING-MKT-014|ING-MKT-017", "135", "137.5", "140", "VND/g",
          "Observed min and max; arithmetic midpoint is explicitly modeled rather than observed"
        ],
        "ING-SCN-006" => [
          "ING-MKT-009|ING-MKT-010|ING-MKT-013|ING-MKT-015|ING-MKT-018",
          "150", "183", "203", "VND/g",
          "Observed low; selected observed middle; observed high; excludes smoothie and concentrate forms"
        ]
      }.freeze
      BUY_SPECIFICATION_PRODUCTS = {
        "BUY-SPEC-CRO-01" => [ "AF-COM-DEC-BUY-CRO-01", "Bánh croissant", "47" ],
        "BUY-SPEC-CHE-01" => [ "AF-COM-DEC-BUY-CHE-01", "Cheesecake", "48" ],
        "BUY-SPEC-BRO-01" => [ "AF-COM-DEC-BUY-BRO-01", "Brownie chocolate", "49" ],
        "BUY-SPEC-MUF-01" => [ "AF-COM-DEC-BUY-MUF-01", "Muffin", "50" ]
      }.freeze
      BUY_SPECIFICATION_CONTRACTS = {
        "BUY-SPEC-CRO-01" => {
          service_format: "FULLY_BAKED_READY_TO_SERVE",
          direction: "Traditional plain butter croissant; laminated; no filling; " \
            "preferred flaky layers crisp exterior and soft airy interior",
          portion: "ONE_WHOLE_ITEM_PER_SALE"
        },
        "BUY-SPEC-CHE-01" => {
          service_format: "PRE_PORTIONED_READY_TO_SERVE_CHILLED_SLICE",
          direction: "Traditional New York-style cheesecake; smooth moderately firm " \
            "clear cheese flavor and not excessively sweet",
          portion: "ONE_PRE_PORTIONED_SLICE_PER_SALE"
        },
        "BUY-SPEC-BRO-01" => {
          service_format: "PRE_PORTIONED_READY_TO_SERVE_PIECE",
          direction: "Traditional chocolate brownie; no added nuts; moist moderately dense " \
            "and clear chocolate flavor; no positive nut-free allergen-free or " \
            "cross-contact-free representation",
          portion: "ONE_PRE_PORTIONED_PIECE_PER_SALE"
        },
        "BUY-SPEC-MUF-01" => {
          service_format: "FULLY_BAKED_READY_TO_SERVE",
          direction: "Plain vanilla muffin; no filling topping or added inclusion; " \
            "one consistent formulation rather than interchangeable flavors",
          portion: "ONE_WHOLE_ITEM_PER_SALE"
        }
      }.freeze
      PACKAGING_PROFILE_IDS = %w[
        PKG-PROFILE-BEV-STANDARD-DINE-IN PKG-PROFILE-BEV-STANDARD-TAKEAWAY
        PKG-PROFILE-CARBONATED-DINE-IN PKG-PROFILE-CARBONATED-TAKEAWAY
        PKG-PROFILE-THICK-BEVERAGE-DINE-IN PKG-PROFILE-THICK-BEVERAGE-TAKEAWAY
        PKG-PROFILE-SPOONABLE-DINE-IN PKG-PROFILE-SPOONABLE-TAKEAWAY
        PKG-PROFILE-BAKERY-DINE-IN PKG-PROFILE-BAKERY-TAKEAWAY
        PKG-PROFILE-CHILLED-SLICE-DINE-IN PKG-PROFILE-CHILLED-SLICE-TAKEAWAY
        PKG-PROFILE-SANDWICH-DINE-IN PKG-PROFILE-SANDWICH-TAKEAWAY
        PKG-PROFILE-FRIES-DINE-IN PKG-PROFILE-FRIES-TAKEAWAY
      ].freeze

      CAMPAIGN_TASK_STATES = %w[
        COMPLETED_VERIFIED COMPLETED_DOCUMENTATION_ONLY READY_FOR_AUTHORIZATION
        BLOCKED_EXTERNAL_EVIDENCE BLOCKED_OWNER_DECISION BLOCKED_FUNDING
        BLOCKED_PROFESSIONAL_REVIEW OUT_OF_CURRENT_SCOPE NOT_STARTED NOT_APPLICABLE
      ].freeze
      EXPECTED_CAMPAIGN_TASK_STATES = {
        "A-01" => "COMPLETED_DOCUMENTATION_ONLY",
        "A-02" => "COMPLETED_VERIFIED",
        "B-01" => "COMPLETED_VERIFIED",
        "B-02" => "COMPLETED_DOCUMENTATION_ONLY",
        "B-03" => "COMPLETED_VERIFIED",
        "C-01" => "COMPLETED_VERIFIED",
        "C-02" => "COMPLETED_DOCUMENTATION_ONLY",
        "D-01" => "COMPLETED_VERIFIED",
        "D-02" => "COMPLETED_DOCUMENTATION_ONLY",
        "E-01" => "COMPLETED_DOCUMENTATION_ONLY",
        "E-02" => "COMPLETED_DOCUMENTATION_ONLY",
        "F-01" => "COMPLETED_DOCUMENTATION_ONLY",
        "F-02" => "COMPLETED_VERIFIED",
        "G-01" => "COMPLETED_DOCUMENTATION_ONLY",
        "G-02" => "COMPLETED_DOCUMENTATION_ONLY",
        "G-03" => "COMPLETED_VERIFIED",
        "G-04" => "COMPLETED_VERIFIED",
        "X-01" => "COMPLETED_VERIFIED",
        "X-02" => "COMPLETED_VERIFIED",
        "X-03" => "COMPLETED_VERIFIED",
        "X-04" => "BLOCKED_OWNER_DECISION"
      }.freeze
      REVIEW_INDEX_ITEM_STATES = {
        "01-FINAL-BASELINE" => "NOT_STARTED",
        "02-DECISION-PROVENANCE" => "BLOCKED_OWNER_DECISION",
        "03-QUALIFIED-INPUT" => "BLOCKED_PROFESSIONAL_REVIEW",
        "04-OPERATIONAL-EVIDENCE" => "BLOCKED_EXTERNAL_EVIDENCE",
        "05-CANONICAL-SYNCHRONIZATION" => "BLOCKED_EXTERNAL_EVIDENCE",
        "06-PRIOR-FINDINGS" => "COMPLETED_DOCUMENTATION_ONLY",
        "07-BLOCKER-REGISTER" => "COMPLETED_VERIFIED",
        "08-STATIC-VALIDATION" => "COMPLETED_VERIFIED",
        "09-INDEPENDENCE" => "NOT_STARTED",
        "10-SIGNED-OUTPUT" => "NOT_STARTED"
      }.freeze

      EXPECTED_GAP_CLASS_COUNTS = {
        "OWNER_DECISION" => 11,
        "OWNER_FACT_CONFIRMATION" => 1,
        "OBSERVED_OPERATIONAL_EVIDENCE" => 2,
        "DOCUMENTARY_EVIDENCE" => 1,
        "PHYSICAL_TRIAL_EVIDENCE" => 2,
        "COMMERCIAL_OR_PROCUREMENT_EVIDENCE" => 3,
        "QUALIFIED_PROFESSIONAL_INPUT" => 9,
        "INTERNAL_DOCUMENTATION_GAP" => 1,
        "INDEPENDENT_REVIEW" => 2
      }.freeze

      MAKE_MISSING_INPUTS = %w[
        APPROVED_RECIPE_BOM INGREDIENT_PRICE_EVIDENCE UNIT_CONVERSION
        MEASURED_YIELD_WASTE BATCH_ALLOCATION CHANNEL_PACKAGING
      ].freeze
      BUY_MISSING_INPUTS = %w[
        FINISHED_PRODUCT_SPECIFICATION PURCHASE_PRICE_EVIDENCE
        LANDED_COST_COMPONENTS SALEABLE_PORTIONS MEASURED_LOSS CHANNEL_PACKAGING
      ].freeze

      MAKE_UNSUPPORTED_FACT_FIELDS = %w[
        measurement_line_reference shared_preparation_component
        ingredient_identity_and_specification approved_substitute supplier_or_brand
        purchase_unit preparation_unit conversion_requirement gross_input_quantity
        usable_quantity actual_quantity_consumed_per_batch batch_output
        number_of_saleable_portions portion_quantity_for_variant
        preparation_loss_or_waste measured_loss_reason
        dine_in_packaging_components_and_quantities
        takeaway_packaging_components_and_quantities measurement_date
        operator_or_observer evidence_or_source_reference
        notes_and_unresolved_discrepancies
      ].freeze
      BUY_UNSUPPORTED_FACT_FIELDS = %w[
        finished_product_specification accepted_flavor_and_formulation_identity
        accepted_physical_size_or_weight accepted_saleable_portion_definition
        brand_or_manufacturer supplier_identity purchase_quantity purchase_unit
        condition_on_receipt unit_conversion quantity_received
        number_of_saleable_portions accepted_quotation_reference
        quoted_unit_purchase_price actual_unit_purchase_price
        freight_and_other_direct_purchase_costs delivery_to_first_branch_evidence
        delivery_location minimum_order_quantity source_vat_tax_evidence
        quotation_date quotation_valid_until handling_and_preparation_instructions
        defect_or_rejection_criteria lot_batch_expiry_traceability_evidence
        required_remaining_shelf_life_on_receipt
        actual_measured_loss_or_unsaleable_quantity unsaleable_quantity_reason
        receiving_acceptance_status receiving_acceptance_evidence_reference
      ].freeze
      COSTING_UNSUPPORTED_FACT_FIELDS = %w[
        bom_line_number direct_cost_classification ingredient_identity_and_specification
        approved_substitute supplier brand purchase_quantity purchase_unit
        package_quantity preparation_quantity preparation_unit unit_conversion
        evidence_reference quoted_price quoted_price_evidence_type
        quoted_price_source_reference actual_invoiced_or_purchased_price
        actual_price_evidence_type actual_price_source_reference currency
        source_tax_information freight delivery_cost discount landed_cost_basis
        purchase_branch_or_location evidence_date quote_or_invoice_valid_until
        effective_from effective_to preparation_yield waste_quantity waste_unit
        waste_or_remake_evidence batch_output_quantity batch_allocation_method
        dine_in_packaging_identity dine_in_packaging_quantity
        dine_in_packaging_unit takeaway_packaging_identity
        takeaway_packaging_quantity takeaway_packaging_unit
        gross_margin_calculation_basis missing_input_notes
      ].freeze

      EVIDENCE_DISPOSITIONS = %w[PENDING ACCEPTED REJECTED QUARANTINED].freeze
      REVIEWED_EVIDENCE_DISPOSITIONS = %w[ACCEPTED REJECTED QUARANTINED].freeze
      EVIDENCE_RECORDING_STATUSES = %w[NOT_RECORDED RECORDED].freeze
      ACCEPTED_PROVENANCE_FIELDS = %w[
        product variant channel branch run_or_transaction_reference event_date
        event_timezone received_date sha256_digest original_or_normalized
        limitations_unknowns_conflicts confidentiality_class
      ].freeze

      def initialize(root: Pathname(__dir__).join("../../..").expand_path)
        @root = Pathname(root).expand_path
      end

      def call
        @errors = []
        tables = load_tables
        validate_schemas(tables)
        fail! unless @errors.empty?
        validate_buy_make(tables.fetch(:buy_make))

        pricing = pricing_inventory
        allocation = allocation_inventory(tables.fetch(:buy_make))
        make = row_inventory(tables.fetch(:make), variant_header: "approved_variant")
        buy = row_inventory(tables.fetch(:buy), variant_header: "approved_costing_variant")
        costing = row_inventory(tables.fetch(:costing), variant_header: "approved_variant")
        readiness = readiness_inventory(tables.fetch(:readiness))

        validate_inventory(pricing, allocation, make, buy, costing, readiness)
        validate_fail_closed_costing(tables.fetch(:costing))
        validate_make(tables.fetch(:make))
        validate_buy(tables.fetch(:buy))
        validate_buy_specification(
          tables.fetch(:buy_specification),
          tables.fetch(:buy)
        )
        validate_delegated_decisions(tables.fetch(:delegated_decisions))
        validate_make_candidates(
          tables.fetch(:make_candidates),
          tables.fetch(:make),
          tables.fetch(:delegated_decisions)
        )
        validate_make_yield_scenarios(
          tables.fetch(:make_yield_scenarios),
          tables.fetch(:make_candidates)
        )
        validate_unit_conversions(tables.fetch(:unit_conversions))
        validate_ingredient_requirements(tables.fetch(:ingredient_requirements))
        validate_ingredient_market_evidence(tables.fetch(:ingredient_market_evidence))
        validate_ingredient_scenarios(
          tables.fetch(:ingredient_scenarios),
          tables.fetch(:ingredient_market_evidence)
        )
        validate_make_ingredient_foundation
        validate_make_validation_plans(
          tables.fetch(:make_validation_plans),
          tables.fetch(:make_candidates)
        )
        validate_make_component_candidates(
          tables.fetch(:make_component_candidates),
          tables.fetch(:make_candidates),
          tables.fetch(:make_validation_plans)
        )
        validate_make_validation_program
        validate_management_reporting_policy
        validate_operational_control_policy
        validate_professional_review_dossiers
        validate_readiness(tables.fetch(:readiness), tables.fetch(:costing))
        validate_evidence_inventory(tables.fetch(:evidence_inventory))
        validate_dependency_closure(tables.fetch(:dependency_closure))
        validate_trial_checklist(tables.fetch(:trial_checklist))
        validate_packaging_components(tables.fetch(:packaging_components))
        specified_packaging_rows = validate_packaging_specification(
          tables.fetch(:packaging_specification),
          tables.fetch(:readiness),
          tables.fetch(:packaging_components)
        )
        validate_historical_minimal_packaging_specification
        validate_full_packaging_specification
        validate_make_shared_components(
          tables.fetch(:make_shared_components),
          tables.fetch(:readiness)
        )
        validate_independent_review_index(tables.fetch(:independent_review_index))
        validate_campaign_task_ledger(tables.fetch(:campaign_task_ledger))
        validate_owner_decision_register(tables.fetch(:owner_decision_register))
        owner_decision_dossier_metrics = validate_owner_decision_dossiers
        validate_owner_decision_packet
        validate_scope_rebaseline
        validate_post_merge_integration_status
        validate_cross_workstream_reconciliation

        gap_metrics = validate_gap_register
        ce03_metrics = validate_ce03
        validate_evidence_intake(tables.fetch(:evidence_intake), ce03_metrics)
        fail! unless @errors.empty?

        metrics = {
          products: allocation.map { |item| item.fetch(:product) }.uniq.size,
          combinations: pricing.size,
          make_combinations: costing.count { |item| item.fetch(:method) == "MAKE_IN_HOUSE" },
          buy_combinations: costing.count { |item| item.fetch(:method) == "BUY_FINISHED" },
          verified_costs: tables.fetch(:costing).count { |row| row["verification_status"] == "VERIFIED_ACTUAL_COST" },
          calculable_costs: tables.fetch(:costing).count { |row| !row["unit_cost_result_vnd"].to_s.empty? },
          evidence_inventory_items: tables.fetch(:evidence_inventory).size,
          evidence_intake_items: tables.fetch(:evidence_intake).size,
          external_dependency_items: tables.fetch(:dependency_closure).size,
          canonical_dependency_model_items: tables.fetch(:dependency_closure).size,
          trial_checklist_items: tables.fetch(:trial_checklist).size,
          packaging_requirements: tables.fetch(:packaging_specification).size,
          specified_packaging_rows: specified_packaging_rows,
          physically_validated_packaging_rows: tables.fetch(:packaging_specification).count do |row|
            row["sample_inspection_acceptance"] != "NOT_PERFORMED_NOT_AUTHORIZED"
          end,
          packaging_component_profiles: tables.fetch(:packaging_components).size,
          buy_internal_specifications: tables.fetch(:buy_specification).size,
          delegated_decisions: tables.fetch(:delegated_decisions).size,
          make_candidate_recipes: tables.fetch(:make_candidates).size,
          make_candidate_products: tables.fetch(:make_candidates).map { |row| row["product"] }.uniq.size,
          make_yield_scenarios: tables.fetch(:make_yield_scenarios).size,
          unit_conversion_rules: tables.fetch(:unit_conversions).size,
          ingredient_requirements: tables.fetch(:ingredient_requirements).size,
          ingredient_public_market_references: tables.fetch(:ingredient_market_evidence).size,
          ingredient_public_scenarios: tables.fetch(:ingredient_scenarios).size,
          make_validation_plans: tables.fetch(:make_validation_plans).size,
          shared_component_candidates: tables.fetch(:make_component_candidates).size,
          actual_make_runs: tables.fetch(:make_validation_plans).sum do |row|
            Integer(row["actual_run_count"], 10)
          end,
          accepted_make_runs: tables.fetch(:make_validation_plans).sum do |row|
            Integer(row["accepted_run_count"], 10)
          end,
          management_reporting_policy_decisions: 4,
          actual_management_reporting_datasets: 0,
          operational_control_policy_decisions: 6,
          actual_controlled_operating_days: 0,
          professional_review_dossiers: 7,
          professional_conclusions_received: 0,
          make_shared_component_rows: tables.fetch(:make_shared_components).size,
          independent_review_index_items: tables.fetch(:independent_review_index).size,
          campaign_tasks: tables.fetch(:campaign_task_ledger).size,
          owner_decision_preparations: tables.fetch(:owner_decision_register).size,
          owner_decision_approvals: tables.fetch(:owner_decision_register).count do |row|
            row["decision_status"].to_s.start_with?("OWNER_APPROVED_")
          end,
          owner_decision_dossiers: owner_decision_dossier_metrics.fetch(:count),
          owner_decision_dossier_approvals: owner_decision_dossier_metrics.fetch(:approval_count),
          owner_decision_dependencies: tables.fetch(:dependency_closure).count do |row|
            row["campaign_state"] == "BLOCKED_OWNER_DECISION"
          end,
          out_of_current_scope_dependencies: tables.fetch(:dependency_closure).count do |row|
            row["campaign_state"] == "OUT_OF_CURRENT_SCOPE"
          end,
          professional_review_dependencies: tables.fetch(:dependency_closure).count do |row|
            row["campaign_state"] == "BLOCKED_PROFESSIONAL_REVIEW"
          end,
          current_scope_dependency_items: tables.fetch(:dependency_closure).count do |row|
            row["campaign_state"] != "OUT_OF_CURRENT_SCOPE"
          end,
          management_reporting_data_dependencies: tables.fetch(:dependency_closure).count do |row|
            row["dependency_group"] == "MANAGEMENT_REPORTING_DATA_INPUTS"
          end,
          operational_activation_dependencies: tables.fetch(:dependency_closure).count do |row|
            row["dependency_group"] == "OPERATIONAL_CONTROL_ACTIVATION"
          end,
          atomic_gaps: gap_metrics.fetch(:count),
          ce03_ballots: ce03_metrics.fetch(:count),
          historical_owner_deferred_buy_records: ce03_metrics.fetch(:owner_deferred_buy_count)
        }.freeze

        ProgramAuditResult.new(metrics: metrics, artifact_digests: artifact_digests).freeze
      end

      private

      def load_tables
        SCHEMAS.keys.to_h do |key|
          [ key, CSV.read(path(key), headers: true) ]
        rescue CSV::MalformedCSVError, Errno::ENOENT => error
          @errors << "#{key}: cannot parse CSV: #{error.message}"
          [ key, CSV.parse(SCHEMAS.fetch(key).join(",") + "\n", headers: true) ]
        end
      end

      def validate_schemas(tables)
        SCHEMAS.each do |key, expected|
          actual = tables.fetch(key).headers
          check(actual == expected, "#{key}: exact CSV schema mismatch")
          duplicates = actual.compact.tally.select { |_header, count| count > 1 }.keys
          check(duplicates.empty?, "#{key}: duplicate CSV headers: #{duplicates.join(', ')}")
          tables.fetch(key).each_with_index do |row, index|
            check(row.fields.size == expected.size,
                  "#{key} row #{index + 1}: exact CSV field count mismatch")
          end
        end
      end

      def pricing_inventory
        text = path(:pricing_specification).read
        section = text[/## 4\. Commercial Baseline V1.*?(?=\n## 5\.)/m]
        unless section
          @errors << "pricing specification: Commercial Baseline V1 section missing"
          return []
        end

        rows = section.lines.filter_map do |line|
          next unless line.start_with?("| TBD |")

          cells = markdown_cells(line)
          next unless cells.size == 5

          variants = cells.fetch(3).split(%r{\s*/\s*})
          prices = cells.fetch(4).split(%r{\s*/\s*}).map { |value| integer(value.delete(","), "pricing amount") }
          check(variants.size == prices.size, "pricing specification: Variant/price count mismatch for #{cells.fetch(1)}")
          variants.zip(prices).map do |variant, price|
            { product: cells.fetch(1), variant: variant, price: price }
          end
        end
        rows.flatten
      end

      def allocation_inventory(table)
        table.flat_map do |row|
          row.fetch("approved_costing_variants").split("|").map do |variant|
            {
              product: row.fetch("product"),
              variant: variant,
              method: row.fetch(BUY_MAKE_DECISION_HEADER)
            }
          end
        end
      end

      def row_inventory(table, variant_header:)
        table.map do |row|
          {
            product: row.fetch("product"),
            variant: row.fetch(variant_header),
            method: row.fetch("buy_vs_make_decision"),
            price: integer(row.fetch("proposed_selling_price_vnd"), "proposed_selling_price_vnd")
          }
        end
      end

      def readiness_inventory(table)
        table.map do |row|
          {
            product: row.fetch("product"),
            variant: row.fetch("variant"),
            method: row.fetch("buy_make")
          }
        end
      end

      def validate_inventory(pricing, allocation, make, buy, costing, readiness)
        check(pricing.size == 52, "pricing specification: expected 52 combinations")
        check(pricing.map { |item| key(item) }.uniq.size == 52, "pricing specification: duplicate combination")
        check(allocation.size == 52, "buy/make allocation: expected 52 combinations")
        check(allocation.map { |item| item.fetch(:product) }.uniq.size == 28, "buy/make allocation: expected 28 Products")
        check(allocation.count { |item| item.fetch(:method) == "MAKE_IN_HOUSE" } == 48,
              "buy/make allocation: expected 48 MAKE combinations")
        check(allocation.count { |item| item.fetch(:method) == "BUY_FINISHED" } == 4,
              "buy/make allocation: expected 4 BUY combinations")

        expected_keys = pricing.map { |item| key(item) }
        assert_exact_keys("buy/make allocation", allocation, expected_keys)
        assert_exact_keys("MAKE input", make, expected_keys & allocation.select { |item| item.fetch(:method) == "MAKE_IN_HOUSE" }.map { |item| key(item) })
        assert_exact_keys("BUY input", buy, expected_keys & allocation.select { |item| item.fetch(:method) == "BUY_FINISHED" }.map { |item| key(item) })
        assert_exact_keys("costing input", costing, expected_keys)
        assert_exact_keys("readiness matrix", readiness, expected_keys)

        allocation_by_key = allocation.to_h { |item| [ key(item), item.fetch(:method) ] }
        pricing_by_key = pricing.to_h { |item| [ key(item), item.fetch(:price) ] }
        (make + buy + costing).each do |item|
          item_key = key(item)
          check(item.fetch(:method) == allocation_by_key[item_key], "#{item_key.join(' / ')}: sourcing method mismatch")
          check(item.fetch(:price) == pricing_by_key[item_key], "#{item_key.join(' / ')}: selling-price mismatch")
        end
        readiness.each do |item|
          check(item.fetch(:method) == allocation_by_key[key(item)], "#{key(item).join(' / ')}: readiness sourcing mismatch")
        end
      end

      def validate_buy_make(table)
        check(table.size == 28, "buy/make allocation: expected 28 Product rows")
        table.each_with_index do |row, index|
          label = "buy/make row #{index + 1}"
          check(row["owner_decision_status"] == "OWNER_CONFIRMED", "#{label}: decision must remain OWNER_CONFIRMED")
          check(%w[MAKE_IN_HOUSE BUY_FINISHED].include?(row[BUY_MAKE_DECISION_HEADER]), "#{label}: unsupported sourcing method")
          check(!blank?(row["approved_costing_variants"]), "#{label}: approved costing variants missing")
        end
      end

      def validate_fail_closed_costing(table)
        check(table.size == 52, "costing input: expected 52 rows")
        table.each_with_index do |row, index|
          label = "costing row #{index + 1}"
          check(row["channel_scope"] == "Dine-in + Takeaway", "#{label}: channel scope mismatch")
          check(row["price_scope"] == "First Branch / first Price Version", "#{label}: price scope mismatch")
          check(row["verification_status"] == "MISSING_INPUT", "#{label}: unsupported verification status")
          check(row["calculation_status"] == "NOT_CALCULABLE_MISSING_EVIDENCE", "#{label}: unsupported calculation status")
          check(row["future_calculation_eligibility"] == "FUTURE_ELIGIBLE_AFTER_REQUIRED_EVIDENCE",
                "#{label}: future eligibility mismatch")
          %w[unit_cost_result_vnd gross_margin_amount_vnd gross_margin_percentage].each do |field|
            check(blank?(row[field]), "#{label}: #{field} must remain blank while evidence is missing")
          end
          check(!blank?(row["public_candidate_evidence_references"]), "#{label}: source references missing")
          check(!blank?(row["blocking_inputs"]), "#{label}: unresolved dependency missing")
          check(!blank?(row["next_concrete_action"]), "#{label}: next action missing")
          COSTING_UNSUPPORTED_FACT_FIELDS.each do |field|
            check(blank?(row[field]), "#{label}: #{field} must remain blank without accepted evidence")
          end
        end
      end

      def validate_make(table)
        check(table.size == 48, "MAKE input: expected 48 rows")
        table.each_with_index do |row, index|
          label = "MAKE row #{index + 1}"
          check(row["buy_vs_make_decision"] == "MAKE_IN_HOUSE", "#{label}: sourcing mismatch")
          check(row["recipe_approval_status"] == "MISSING_INPUT_NOT_OWNER_APPROVED", "#{label}: Recipe approval must remain missing")
          %w[ingredient_measurement_status yield_measurement_status waste_measurement_status dine_in_packaging_measurement_status takeaway_packaging_measurement_status].each do |field|
            check(row[field] == "MISSING_INPUT", "#{label}: #{field} must remain MISSING_INPUT")
          end
          MAKE_UNSUPPORTED_FACT_FIELDS.each do |field|
            check(blank?(row[field]), "#{label}: #{field} must remain blank without accepted evidence")
          end
        end
      end

      def validate_buy(table)
        check(table.size == 4, "BUY input: expected 4 rows")
        table.each_with_index do |row, index|
          label = "BUY row #{index + 1}"
          check(row["buy_vs_make_decision"] == "BUY_FINISHED", "#{label}: sourcing mismatch")
          check(row["verification_status"] == "MISSING_INPUT", "#{label}: verification must remain MISSING_INPUT")
          check(blank?(row["acceptance_specification_status"]), "#{label}: unsupported specification acceptance")
          check(blank?(row["actual_purchase_transaction_reference"]), "#{label}: unsupported transaction reference")
          BUY_UNSUPPORTED_FACT_FIELDS.each do |field|
            check(blank?(row[field]), "#{label}: #{field} must remain blank without accepted evidence")
          end
        end
      end

      def validate_buy_specification(table, buy_table)
        check(table.size == BUY_SPECIFICATION_PRODUCTS.size,
              "BUY specification: expected four delegated internal specifications")
        check(table.map { |row| row["specification_id"] } == BUY_SPECIFICATION_PRODUCTS.keys,
              "BUY specification: exact identity and order mismatch")

        buy_by_product = buy_table.to_h { |row| [ row["product"], row ] }
        table.each_with_index do |row, index|
          label = "BUY specification row #{index + 1}"
          SCHEMAS.fetch(:buy_specification).each do |field|
            check(!blank?(row[field]), "#{label}: #{field} is required")
          end
          expected = BUY_SPECIFICATION_PRODUCTS[row["specification_id"]]
          next @errors << "#{label}: unexpected specification ID" unless expected

          decision_id, product, costing_row = expected
          contract = BUY_SPECIFICATION_CONTRACTS.fetch(row["specification_id"])
          check(row.values_at("decision_id", "product", "costing_row") == [ decision_id, product, costing_row ],
                "#{label}: exact decision/Product/costing-row mapping mismatch")
          check(row["service_format"] == contract.fetch(:service_format),
                "#{label}: delegated service format drift")
          check(row["flavor_formulation_direction"] == contract.fetch(:direction),
                "#{label}: delegated Product direction drift")
          check(row["saleable_portion"] == contract.fetch(:portion),
                "#{label}: delegated saleable portion drift")
          check(row["classification"] == "OWNER_DELEGATED_DECISION",
                "#{label}: classification must remain OWNER_DELEGATED_DECISION")
          check(row["physical_specification_status"].start_with?("REQUIRES_EXACT_SUPPLIER_"),
                "#{label}: exact physical specification must remain externally evidenced")
          check(row["downstream_status"] ==
                "INTERNAL_SPECIFICATION_COMPLETE__SUPPLIER_PROCUREMENT_RECEIPT_PHYSICAL_AND_COST_EVIDENCE_MISSING",
                "#{label}: downstream evidence boundary mismatch")
          check(row["external_action_status"] == "NOT_PERFORMED_NOT_AUTHORIZED",
                "#{label}: external action must remain unperformed and unauthorized")
          check(row["reversible"] == "YES_BEFORE_EXTERNAL_COMMITMENT",
                "#{label}: reversibility boundary mismatch")
          check(row["packaging_requirement_ids"] ==
                "PKG-#{costing_row.rjust(3, '0')}-DINE_IN|PKG-#{costing_row.rjust(3, '0')}-TAKEAWAY",
                "#{label}: exact packaging dependency mismatch")
          check(buy_by_product.key?(product), "#{label}: no canonical BUY Product row")
        end

        muffin = table.find { |row| row["product"] == "Muffin" }
        check(muffin && muffin["flavor_formulation_direction"].include?("Plain vanilla muffin"),
              "BUY specification: delegated Muffin direction missing")
        brownie = table.find { |row| row["product"] == "Brownie chocolate" }
        check(brownie && brownie["allergen_cross_contact_requirement"].include?("positive free-from claims remain prohibited"),
              "BUY specification: Brownie free-from boundary missing")
      end

      def validate_delegated_decisions(table)
        check(table.map { |row| row["decision_id"] } == DELEGATED_DECISION_IDS,
              "delegated decision register: exact decision identity and order mismatch")
        check(table_claim_digest(table, SCHEMAS.fetch(:delegated_decisions)) ==
              DELEGATED_DECISION_CONTENT_SHA256,
              "delegated decision register: reviewed full-row content digest mismatch")
        table.each_with_index do |row, index|
          label = "delegated decision row #{index + 1}"
          SCHEMAS.fetch(:delegated_decisions).each do |field|
            check(!blank?(row[field]), "#{label}: #{field} is required")
          end
          check(row["classification"] == "OWNER_DELEGATED_DECISION",
                "#{label}: classification mismatch")
          check(row["decision_date"] == "2026-12-03", "#{label}: decision date mismatch")
          check(%w[YES YES_BEFORE_EXTERNAL_COMMITMENT].include?(row["reversible"]),
                "#{label}: decision must record reversibility")
          check(row["further_external_evidence_or_human_authorization_required"].include?("REQUIRES_EXTERNAL_AUTHORIZATION"),
                "#{label}: external-authorization boundary missing")
          check(row["relationship_to_history"].include?("preserves"),
                "#{label}: historical decision relationship missing")
        end
      end

      def validate_make_candidates(table, canonical_make, decisions)
        check(table.size == 48, "MAKE candidates: expected 48 Product/Variant rows")
        expected_ids = (1..48).map { |index| format("MAKE-CAND-%03d", index) }
        check(table.map { |row| row["candidate_recipe_id"] } == expected_ids,
              "MAKE candidates: exact identity and order mismatch")
        expected_keys = canonical_make.map { |row| [ row["product"], row["approved_variant"] ] }
        actual_keys = table.map { |row| [ row["product"], row["variant"] ] }
        check(actual_keys == expected_keys, "MAKE candidates: canonical Product/Variant mapping mismatch")
        product_order = table.map { |row| row["product"] }.uniq
        check(product_order.size == 24, "MAKE candidates: expected 24 Product directions")
        decisions_by_product = product_order.each_with_index.to_h do |product, index|
          [ product, format("AF-COM-DEC-MAKE-%03d", index + 1) ]
        end
        decisions_by_id = decisions.to_h { |row| [ row["decision_id"], row ] }
        check(table_claim_digest(table, MAKE_CANDIDATE_CLAIM_FIELDS) == MAKE_CANDIDATE_CLAIMS_SHA256,
              "MAKE candidates: reviewed claim content digest mismatch")
        check(table_claim_digest(table, SCHEMAS.fetch(:make_candidates)) == MAKE_CANDIDATE_CONTENT_SHA256,
              "MAKE candidates: reviewed full-row content digest mismatch")

        table.each_with_index do |row, index|
          label = "MAKE candidate row #{index + 1}"
          SCHEMAS.fetch(:make_candidates).each do |field|
            check(!blank?(row[field]), "#{label}: #{field} is required")
          end
          check(row["decision_id"] == decisions_by_product[row["product"]],
                "#{label}: Product decision mapping mismatch")
          decision = decisions_by_id[row["decision_id"]]
          check(decision && decision["scope"] == row["product"],
                "#{label}: delegated decision Product scope mismatch")
          check(decision && decision["decision_statement"] ==
                "Adopt candidate direction: #{row['product_direction']}",
                "#{label}: Product direction does not match delegated decision")
          check(decision && decision["evidence_and_sources"].include?("tracks #{row['selected_source_track']}"),
                "#{label}: selected source track does not match delegated provenance")
          check(row["size_decision_id"] == "AF-COM-DEC-SIZE-01",
                "#{label}: size decision mapping mismatch")
          check(row["candidate_version"] == "v0.1-UNTESTED-2026-12-03",
                "#{label}: candidate version drift")
          check(row["decision_classification"] == "OWNER_DELEGATED_DECISION",
                "#{label}: decision classification mismatch")
          check(row["formula_classification"] == "PROVISIONAL_RECOMMENDATION",
                "#{label}: candidate formula must remain provisional")
          check(row["recipe_approval_status"] == "INTERNAL_CANDIDATE_SPECIFIED_NOT_APPROVED",
                "#{label}: Recipe candidate must remain unapproved")
          check(row["physical_validation_status"] ==
                "REQUIRES_PHYSICAL_VALIDATION__NOT_PERFORMED_NOT_AUTHORIZED",
                "#{label}: physical-validation boundary mismatch")
          check(row["external_action_status"] == "NOT_PERFORMED_NOT_AUTHORIZED",
                "#{label}: external action must remain unperformed and unauthorized")
          expected_target = MAKE_SIZE_TARGETS[row["variant"]] || MAKE_SINGLE_TARGETS[row["product"]]
          check(!expected_target.nil?, "#{label}: no bounded target contract")
          check(row.values_at("target_serving_quantity", "target_serving_unit") == expected_target,
                "#{label}: target quantity/unit mismatch") if expected_target
          if MAKE_SIZE_TARGETS.key?(row["variant"])
            check(row["scaling_basis"] ==
                  "INDEPENDENT_VARIANT_TRIAL_TO_TARGET__NO_LINEAR_SCALING_APPROVED",
                  "#{label}: S/M/L must remain independently trialed")
          else
            check(row["scaling_basis"] == "ONE_SIZE_INDEPENDENT_TRIAL_TO_TARGET",
                  "#{label}: one-size scaling boundary mismatch")
          end
        end

        table.group_by { |row| row["product"] }.each do |product, rows|
          next unless rows.map { |row| row["variant"] }.sort == MAKE_SIZE_TARGETS.keys.sort

          check(rows.map { |row| row["candidate_formula_and_units"] }.uniq.size == 3,
                "MAKE candidates: #{product} S/M/L formulas must be independently specified")
          rows.each do |row|
            check(row["candidate_formula_and_units"].start_with?("Independent #{row['variant']} candidate"),
                  "MAKE candidates: #{product} / #{row['variant']} formula lacks independent Variant identity")
          end
        end
      end

      def validate_make_yield_scenarios(table, candidates)
        product_order = candidates.map { |row| row["product"] }.uniq
        check(table.size == 24, "MAKE yield scenarios: expected 24 Product rows")
        check(table.map { |row| row["product"] } == product_order,
              "MAKE yield scenarios: exact Product identity and order mismatch")
        check(table_claim_digest(table, SCHEMAS.fetch(:make_yield_scenarios)) ==
              MAKE_YIELD_SCENARIO_CONTENT_SHA256,
              "MAKE yield scenarios: reviewed content digest mismatch")
        table.each_with_index do |row, index|
          label = "MAKE yield scenario row #{index + 1}"
          SCHEMAS.fetch(:make_yield_scenarios).each do |field|
            check(!blank?(row[field]), "#{label}: #{field} is required")
          end
          check(row["yield_record_id"] == format("YW-%03d", index + 1),
                "#{label}: yield identity mismatch")
          check(row["decision_id"] == format("AF-COM-DEC-MAKE-%03d", index + 1),
                "#{label}: decision mapping mismatch")
          losses = %w[low_loss_percent base_loss_percent high_loss_percent].map do |field|
            integer(row[field], "#{label} #{field}")
          end
          check(losses.compact.size == 3 && losses.each_cons(2).all? { |left, right| left < right },
                "#{label}: low/base/high loss values must be strictly increasing")
          check(row["scenario_scope"] == "SENSITIVITY_ONLY_NOT_OBSERVED_EXPECTATION",
                "#{label}: scenario evidence boundary mismatch")
          check(row["scenario_classification"] == "PROVISIONAL_RECOMMENDATION",
                "#{label}: scenario classification mismatch")
          check(row["cost_use_status"] ==
                "MUST_NOT_POPULATE_CANONICAL_COSTING_OR_VERIFICATION",
                "#{label}: canonical cost prohibition missing")
          check(row["approval_status"] == "NOT_APPROVED_REQUIRES_PHYSICAL_VALIDATION",
                "#{label}: approval boundary mismatch")
        end
      end

      def validate_unit_conversions(table)
        check(table.size == 10, "unit conversions: expected 10 rules")
        check(table.map { |row| row["conversion_id"] } ==
              (1..10).map { |index| format("UC-%03d", index) },
              "unit conversions: exact identity and order mismatch")
        check(table_claim_digest(table, UNIT_CONVERSION_CLAIM_FIELDS) == UNIT_CONVERSION_CLAIMS_SHA256,
              "unit conversions: reviewed rule content digest mismatch")
        table.each_with_index do |row, index|
          label = "unit conversion row #{index + 1}"
          SCHEMAS.fetch(:unit_conversions).each do |field|
            check(!blank?(row[field]), "#{label}: #{field} is required")
          end
          expected_verified = index < 2 ? "YES" : "NO"
          check(row["permitted_for_verified_cost"] == expected_verified,
                "#{label}: verified-cost conversion boundary mismatch")
        end
      end

      def validate_ingredient_requirements(table)
        check(table.size == 43, "Ingredient requirements: expected 43 requirement rows")
        check(table.map { |row| row["ingredient_requirement_id"] } ==
              (1..43).map { |index| format("ING-REQ-%03d", index) },
              "Ingredient requirements: exact identity and order mismatch")
        check(table_claim_digest(table, SCHEMAS.fetch(:ingredient_requirements)) ==
              INGREDIENT_REQUIREMENT_CONTENT_SHA256,
              "Ingredient requirements: reviewed content digest mismatch")
        table.each_with_index do |row, index|
          label = "Ingredient requirement row #{index + 1}"
          SCHEMAS.fetch(:ingredient_requirements).each do |field|
            check(!blank?(row[field]), "#{label}: #{field} is required")
          end
          check(row["actual_supplier_evidence_status"] ==
                "NO_ACCEPTED_QUOTE_NO_RECEIPT_NO_LANDED_COST",
                "#{label}: supplier evidence boundary mismatch")
          check(row["approved_substitute_rule"] ==
                "NO_SUBSTITUTE_APPROVED__SEPARATE_EVIDENCE_AND_DECISION_REQUIRED",
                "#{label}: substitute boundary mismatch")
          check(row["classification"] == "INTERNAL_REQUIREMENT_NOT_APPROVED_SKU",
                "#{label}: SKU classification mismatch")
        end
      end

      def validate_ingredient_market_evidence(table)
        check(table.size == 37, "Ingredient market evidence: expected 37 dated public listings")
        check(table.map { |row| row["evidence_id"] } ==
              (1..37).map { |index| format("ING-MKT-%03d", index) },
              "Ingredient market evidence: exact identity and order mismatch")
        check(table.map { |row| row["evidence_classification"] }.tally ==
              { "PUBLIC_LISTED_PRICE" => 36, "UNVERIFIED" => 1 },
              "Ingredient market evidence: expected 36 clear prices and one conflict")
        check(table_claim_digest(table, SCHEMAS.fetch(:ingredient_market_evidence)) ==
              INGREDIENT_MARKET_CONTENT_SHA256,
              "Ingredient market evidence: reviewed content digest mismatch")
        source_rows = ingredient_market_source_rows
        check(source_rows.size == 37,
              "Ingredient market evidence: source Markdown must contain 37 rows")
        table.each_with_index do |row, index|
          label = "Ingredient market evidence row #{index + 1}"
          SCHEMAS.fetch(:ingredient_market_evidence).each do |field|
            check(!blank?(row[field]), "#{label}: #{field} is required")
          end
          check(row["price_observed_date"] == "2026-11-24", "#{label}: observed date mismatch")
          check(row["source_url"].start_with?("https://"), "#{label}: first-party source URL missing")
          check(row["supplier_quote_status"] == "NOT_OBTAINED_NOT_REQUESTED",
                "#{label}: supplier quote must remain absent")
          check(row["actual_purchase_status"] == "NOT_OBTAINED_NOT_PURCHASED",
                "#{label}: purchase must remain absent")
          check(row["landed_cost_status"] == "NOT_ESTABLISHED",
                "#{label}: landed cost must remain unestablished")
          expected = source_rows[index]
          check(expected && row.values_at(
            "evidence_id", "ingredient_family", "candidate_identity", "package", "listed_price_text",
            "normalized_reference_text", "availability_note", "source_id", "source_url", "evidence_classification"
          ) == expected,
                "#{label}: public listing does not match the source Markdown row")
          expected_price_class = row["evidence_classification"] == "PUBLIC_LISTED_PRICE" ?
            "DATED_PUBLIC_REFERENCE_NOT_QUOTE" : "CONFLICTING_PUBLIC_REFERENCE_UNVERIFIED"
          check(row["price_classification"] == expected_price_class,
                "#{label}: price classification does not match source evidence")
          expected_scenario_use = row["evidence_classification"] == "PUBLIC_LISTED_PRICE" ?
            "MAY_SUPPORT_BOUNDED_PROVISIONAL_SCENARIO_ONLY" : "EXCLUDED_UNTIL_CONFLICT_RESOLVED"
          check(row["scenario_use_status"] == expected_scenario_use,
                "#{label}: scenario-use boundary does not match source evidence")
        end
      end

      def validate_ingredient_scenarios(table, market_evidence)
        check(table.size == 6, "Ingredient scenarios: expected six bounded groups")
        check(table.map { |row| row["scenario_id"] } ==
              (1..6).map { |index| format("ING-SCN-%03d", index) },
              "Ingredient scenarios: exact identity and order mismatch")
        check(table_claim_digest(table, SCHEMAS.fetch(:ingredient_scenarios)) ==
              INGREDIENT_SCENARIO_CONTENT_SHA256,
              "Ingredient scenarios: reviewed content digest mismatch")
        evidence_by_id = market_evidence.to_h { |row| [ row["evidence_id"], row ] }
        table.each_with_index do |row, index|
          label = "Ingredient scenario row #{index + 1}"
          SCHEMAS.fetch(:ingredient_scenarios).each do |field|
            check(!blank?(row[field]), "#{label}: #{field} is required")
          end
          references = row["evidence_ids"].split("|")
          check((references - evidence_by_id.keys).empty?, "#{label}: unknown market evidence reference")
          contract = INGREDIENT_SCENARIO_CONTRACTS[row["scenario_id"]]
          check(contract && row.values_at(
            "evidence_ids", "low_reference_vnd_per_unit", "base_reference_vnd_per_unit",
            "high_reference_vnd_per_unit", "unit", "selection_rule"
          ) == contract,
                "#{label}: scenario derivation contract mismatch")
          values = %w[
            low_reference_vnd_per_unit base_reference_vnd_per_unit high_reference_vnd_per_unit
          ].map { |field| Float(row[field]) }
          check(values.each_cons(2).all? { |left, right| left < right },
                "#{label}: low/base/high scenario values must be strictly increasing")
          observed_values = references.flat_map do |evidence_id|
            normalized_reference_values(evidence_by_id.fetch(evidence_id)["normalized_reference_text"])
          end
          check(!observed_values.empty? && values.first == observed_values.min && values.last == observed_values.max,
                "#{label}: low/high scenario values must equal referenced observed bounds")
          if row["selection_rule"].include?("midpoint")
            check(values.fetch(1) == (values.first + values.last) / 2,
                  "#{label}: modeled base must equal the low/high arithmetic midpoint")
          else
            check(observed_values.include?(values.fetch(1)),
                  "#{label}: selected base must be an observed referenced value")
          end
          check(row["classification"] == "INDICATIVE_CATEGORY_SCENARIO_NOT_SUBSTITUTION",
                "#{label}: scenario classification mismatch")
          check(row["canonical_cost_use_status"] ==
                "MUST_NOT_POPULATE_CANONICAL_COSTING_OR_VERIFICATION",
                "#{label}: canonical cost prohibition missing")
          check(row["supplier_quote_status"] == "NOT_OBTAINED_NOT_REQUESTED" &&
                row["actual_purchase_status"] == "NOT_OBTAINED_NOT_PURCHASED" &&
                row["landed_cost_status"] == "NOT_ESTABLISHED",
                "#{label}: scenario promoted beyond public-reference evidence")
        rescue ArgumentError, TypeError
          @errors << "#{label}: scenario values must be numeric"
        end
      end

      def validate_make_ingredient_foundation
        text = path(:make_ingredient_foundation).read
        check(text.include?("INTERNAL_CANDIDATE_FOUNDATION_COMPLETE_NOT_APPROVED_OR_PHYSICALLY_VALIDATED"),
              "MAKE/Ingredient foundation: exact assurance state missing")
        check(text.include?("no linear Ingredient scaling is approved"),
              "MAKE/Ingredient foundation: independent Variant boundary missing")
        check(text.include?("36 clear displayed prices plus one conflicting Monin Lychee price"),
              "MAKE/Ingredient foundation: public evidence count/provenance mismatch")
        check(text.include?("verified costing remains 0/52") &&
              text.include?("calculable costing remains 0/52") &&
              text.include?("Commercial Milestone A remains `NOT_COMPLETE`"),
              "MAKE/Ingredient foundation: fail-closed commercial state missing")
      rescue Errno::ENOENT => error
        @errors << "MAKE/Ingredient foundation: cannot read artifact: #{error.message}"
      end

      def validate_make_validation_plans(table, candidates)
        check(table.size == 48, "MAKE validation plans: expected 48 exact Product/Variant plans")
        check(table.map { |row| row["validation_plan_id"] } ==
              (1..48).map { |index| format("MAKE-VAL-%03d", index) },
              "MAKE validation plans: exact identity and candidate order mismatch")
        check(table_claim_digest(table, SCHEMAS.fetch(:make_validation_plans)) ==
              MAKE_VALIDATION_PLAN_CONTENT_SHA256,
              "MAKE validation plans: reviewed full-row content digest mismatch")

        candidates_by_id = candidates.to_h { |row| [ row["candidate_recipe_id"], row ] }
        ranks = []
        planned_conforming_runs = []
        table.each_with_index do |row, index|
          label = "MAKE validation plan row #{index + 1}"
          SCHEMAS.fetch(:make_validation_plans).each do |field|
            check(!blank?(row[field]), "#{label}: #{field} is required")
          end

          candidate = candidates_by_id[row["candidate_recipe_id"]]
          check(candidate && row.values_at("candidate_recipe_id", "product", "variant") ==
                candidate.values_at("candidate_recipe_id", "product", "variant"),
                "#{label}: exact candidate Product/Variant mapping mismatch")
          if candidate
            expected_reference =
              "AFTER_FOUR_COMMERCIAL_MAKE_CANDIDATE_RECIPE_REGISTER.csv##{candidate['candidate_recipe_id']}@#{candidate['candidate_version']}"
            check(row["candidate_formula_reference"] == expected_reference,
                  "#{label}: candidate formula/version reference mismatch")
            check(row["parent_source_track"] == candidate["selected_source_track"],
                  "#{label}: parent source track mismatch")
          end

          rank = integer(row["priority_rank"], "#{label} priority_rank")
          ranks << rank if rank
          range = MAKE_VALIDATION_WAVE_RANGES[row["priority_wave"]]
          check(range&.cover?(rank), "#{label}: priority rank does not match its exact wave") if rank
          MAKE_VALIDATION_PRIORITY_FACTORS.each do |factor|
            check(row["priority_factor_assessment"].include?("#{factor}="),
                  "#{label}: priority factor #{factor} is missing")
          end
          check(row["decision_id"] == "AF-COM-DEC-VAL-01", "#{label}: validation decision mismatch")
          minimum_runs = integer(row["minimum_conforming_runs"], "#{label} minimum_conforming_runs")
          planned_conforming_runs << minimum_runs if minimum_runs
          if row["product"] == "Cà phê muối"
            check(minimum_runs == 6, "#{label}: R04/R05 minimum must remain six non-pooled runs")
            check(row["track_specific_run_requirement"] ==
                  "CM-R04-01:3_INDEPENDENT_CONFORMING|CM-R05-01:3_INDEPENDENT_CONFORMING|R03:PROVENANCE_ONLY_NO_RUN_COUNT",
                  "#{label}: exact R04/R05 3+3 separation contract mismatch")
            check(row["setup_run_rule"] ==
                  "OPTIONAL_SETUP_RUN_PER_R04_OR_R05_TRACK_RETAINED_SEPARATELY_AND_NEVER_COUNTED",
                  "#{label}: R04/R05 setup-run separation mismatch")
            check(row["sample_quantity_rule"].include?("three CM-R04-01 and three CM-R05-01") &&
                  row["repeatability_criteria"].include?("never pool counts or average formulas"),
                  "#{label}: R04/R05 samples and repeatability must remain independently recorded")
          else
            check(minimum_runs == 3, "#{label}: minimum conforming-run contract mismatch")
            check(row["track_specific_run_requirement"] ==
                  "ONE_EXACT_CANDIDATE_VERSION:3_INDEPENDENT_CONFORMING",
                  "#{label}: exact-candidate three-run contract mismatch")
            check(row["setup_run_rule"] ==
                  "OPTIONAL_SETUP_RUN_RETAINED_AS_NONCONFORMING_AND_NEVER_COUNTED_AS_ONE_OF_THREE",
                  "#{label}: setup-run retention rule mismatch")
          end
          if row["validation_mode"] == "BATCH_YIELD_AND_PORTION_ALLOCATION"
            allocation_count = MAKE_BATCH_ALLOCATION_COUNTS[[ row["product"], row["variant"] ]]
            allocation_phrase = allocation_count == 1 ? "allocation" : "allocations"
            check(allocation_count &&
                  row["sample_quantity_rule"].include?("Three independently prepared complete batches") &&
                  row["sample_quantity_rule"].include?(
                    "exactly #{allocation_count} separately measured #{row['variant']} saleable #{allocation_phrase}"
                  ) && row["sample_quantity_rule"].include?("never enlarge or scale the candidate batch"),
                  "#{label}: exact feasible batch sample/allocation design mismatch")
          end
          check(row["equipment_requirements"].include?("scale") &&
                row["equipment_requirements"].include?("resolution") &&
                row["equipment_requirements"].include?("not accuracy claims") &&
                row["equipment_requirements"].include?("timer"),
                "#{label}: measurement equipment capability contract is incomplete")
          small_volume_required = candidate && candidate["candidate_formula_and_units"]
            .scan(/(\d+(?:\.\d+)?) ml/).flatten.any? { |quantity| Float(quantity) < 10 }
          if small_volume_required
            check(row["equipment_requirements"].include?("1-50 ml measuring device <=1 ml"),
                  "#{label}: sub-10 ml Recipe input requires a <=1 ml volume device")
          end
          if candidate
            MAKE_SOURCE_UNIT_TOOL_REQUIREMENTS.each do |pattern, requirement|
              next unless candidate["candidate_formula_and_units"].match?(pattern)

              check(row["equipment_requirements"].include?(requirement),
                    "#{label}: source-unit Recipe input lacks matching measurement equipment")
            end
          end
          check(row["campaign_state"] == "PROTOCOL_READY__EXECUTION_NOT_AUTHORIZED",
                "#{label}: protocol state must remain ready but unauthorized")
          check(row["authorization_status"] == "REQUIRES_EXTERNAL_AUTHORIZATION",
                "#{label}: physical execution must require external authorization")
          check(row["actual_run_count"] == "0" && row["accepted_run_count"] == "0",
                "#{label}: no actual or accepted run may be claimed")
          check(row["external_action_status"] == "NOT_PERFORMED_NOT_AUTHORIZED",
                "#{label}: external action must remain unperformed and unauthorized")
        end

        check(ranks.sort == (1..48).to_a,
              "MAKE validation plans: priority ranks must be unique and complete from 1 through 48")
        expected_wave_counts = MAKE_VALIDATION_WAVE_RANGES.transform_values(&:size)
        check(table.map { |row| row["priority_wave"] }.tally == expected_wave_counts,
              "MAKE validation plans: exact wave counts mismatch")
        actual_batch_keys = table.select do |row|
          row["validation_mode"] == "BATCH_YIELD_AND_PORTION_ALLOCATION"
        end.map { |row| [ row["product"], row["variant"] ] }
        check(actual_batch_keys.sort == MAKE_BATCH_ALLOCATION_COUNTS.keys.sort,
              "MAKE validation plans: exact batch Product/Variant inventory mismatch")
        check(planned_conforming_runs.sum == 147,
              "MAKE validation plans: exact planned conforming-run total must remain 147")
      end

      def validate_make_component_candidates(table, candidates, validation_plans)
        check(table.size == 8, "MAKE component candidates: expected eight exact hypotheses")
        check(table.map { |row| row["component_candidate_id"] } ==
              (1..8).map { |index| format("MAKE-COMP-CAND-%03d", index) },
              "MAKE component candidates: exact identity and order mismatch")
        check(table_claim_digest(table, SCHEMAS.fetch(:make_component_candidates)) ==
              MAKE_COMPONENT_CANDIDATE_CONTENT_SHA256,
              "MAKE component candidates: reviewed full-row content digest mismatch")

        candidates_by_id = candidates.to_h { |row| [ row["candidate_recipe_id"], row ] }
        table.each_with_index do |row, index|
          label = "MAKE component candidate row #{index + 1}"
          SCHEMAS.fetch(:make_component_candidates).each do |field|
            check(!blank?(row[field]), "#{label}: #{field} is required")
          end

          candidate_ids = row["candidate_recipe_ids"].split("|")
          referenced = candidate_ids.filter_map { |candidate_id| candidates_by_id[candidate_id] }
          check(candidate_ids.uniq.size == candidate_ids.size,
                "#{label}: duplicate candidate Recipe reference")
          check(referenced.size == candidate_ids.size,
                "#{label}: unknown candidate Recipe reference")
          check(row["candidate_products"].split("|") ==
                referenced.map { |candidate| candidate["product"] }.uniq,
                "#{label}: candidate Product inventory does not reconcile to Recipe references")
          expected_tracks = referenced.uniq { |candidate| candidate["product"] }
            .map { |candidate| candidate["selected_source_track"] }.join("|")
          check(row["candidate_source_tracks"] == expected_tracks,
                "#{label}: source-track provenance does not reconcile to Recipe references")
          check(row["decision_id"] == "AF-COM-DEC-VAL-03", "#{label}: component decision mismatch")
          check(row["reuse_scope"] ==
                "CANDIDATE_ANALYSIS_ONLY__NO_CANONICAL_OR_OPERATIONAL_REUSE",
                "#{label}: reuse scope exceeds analysis-only authorization")
          check(row["classification"] == "PROVISIONAL_RECOMMENDATION",
                "#{label}: hypothesis classification mismatch")
          check(row["approval_status"] == "CANDIDATE_ONLY_NOT_APPROVED_FOR_REUSE" &&
                row["approved_component_id"] == "NONE_APPROVED",
                "#{label}: no shared component may be claimed approved for reuse")
          check(row["external_action_status"] == "NOT_PERFORMED_NOT_AUTHORIZED",
                "#{label}: external action must remain unperformed and unauthorized")
        end

        validation_plans.each_with_index do |plan, index|
          expected = table.select do |component|
            component["candidate_recipe_ids"].split("|").include?(plan["candidate_recipe_id"])
          end.map { |component| component["component_candidate_id"] }
          expected = [ "NONE_IDENTIFIED_FOR_THIS_CANDIDATE" ] if expected.empty?
          check(plan["shared_component_candidate_ids"] == expected.join("|"),
                "MAKE validation plan row #{index + 1}: shared-component mapping mismatch")
        end
      end

      def validate_make_validation_program
        text = path(:make_validation_program).read
        check(text.include?("**Program state:** `PROTOCOL_READY__EXECUTION_NOT_AUTHORIZED`"),
              "MAKE validation program: exact protocol state missing")
        check(text.include?("**Actual runs:** 0") && text.include?("**Accepted runs:** 0"),
              "MAKE validation program: zero-run assurance missing")
        check(text.include?("Every unchanged exact Product/Variant candidate requires at least three") &&
              text.include?("do not establish statistical assurance"),
              "MAKE validation program: bounded repeatability limitation missing")
        check(text.include?("three separately prepared `CM-R04-01` runs plus three separately prepared `CM-R05-01` runs") &&
              text.include?("147 planned conforming run records"),
              "MAKE validation program: R04/R05 3+3 sample contract missing")
        normalized = text.downcase
        check(MAKE_VALIDATION_PRIORITY_FACTORS.first(6).all? do |factor|
          normalized.include?(factor.downcase.tr("_", " "))
        end, "MAKE validation program: six-factor priority assessment missing")
        check(text.include?("small-quantity scale `0–500 g`") &&
              text.include?("food-contact `1–50 ml` measuring device with `≤1 ml` divisions") &&
              text.include?("timer with `≤1 s`"),
              "MAKE validation program: measurement capability minima missing")
        check(text.include?("Nước chanh S records three allocations, M records two and L records one") &&
              text.include?("never enlarged or implicitly scaled"),
              "MAKE validation program: feasible batch allocation design missing")
        check(text.include?("Candidate source units remain authoritative for first reproduction") &&
              text.include?("They do not approve an automatic metric conversion"),
              "MAKE validation program: source-unit measurement boundary missing")
        check(text.include?("CANDIDATE_ONLY_NOT_APPROVED_FOR_REUSE") &&
              text.include?("approved component ID is `NONE_APPROVED`"),
              "MAKE validation program: zero-approved-component boundary missing")
        check(text.include?("No Ingredient, package, equipment or Product has been acquired, prepared, tasted, measured or tested"),
              "MAKE validation program: non-execution statement missing")
        check(text.include?("Costing remains 0/52 verified and 0/52 calculable") &&
              text.include?("Commercial Milestone A remains `NOT_COMPLETE`"),
              "MAKE validation program: fail-closed commercial state missing")
      rescue Errno::ENOENT => error
        @errors << "MAKE validation program: cannot read artifact: #{error.message}"
      end

      def validate_management_reporting_policy
        text = path(:management_reporting_policy).read
        check(text.include?("INTERNAL_ANALYTICAL_MODEL_COMPLETE__APPLICATION_RUNTIME_NOT_AUTHORIZED_OR_CHANGED"),
              "management reporting policy: exact implementation boundary missing")
        check(text.include?("**Actual AFTER FOUR period datasets supplied:** 0"),
              "management reporting policy: zero-actual-dataset statement missing")
        %w[AF-COM-DEC-RPT-01 AF-COM-DEC-RPT-02 AF-COM-DEC-RPT-03 AF-COM-DEC-RPT-04].each do |decision_id|
          check(text.include?(decision_id),
                "management reporting policy: delegated decision #{decision_id} missing")
        end
        check(text.include?("[period_start, period_end)") && text.include?("`+07:00`"),
              "management reporting policy: half-open period/offset contract missing")
        check(text.include?("cancellation that never reached recognition contributes zero") &&
              text.include?("requires an explicit full reversal"),
              "management reporting policy: cancellation/reversal contract missing")
        check(text.include?("Receipts remain separate cash-flow observations") &&
              text.include?("It is an exception signal, not profit"),
              "management reporting policy: receipt/revenue separation missing")
        check(text.include?("deterministic SHA-256 digest") &&
              text.include?("They do not silently overwrite"),
              "management reporting policy: historical reproducibility contract missing")
        check(text.include?("MISSING_INPUT") && text.include?("SYNTHETIC_TEST_RESULT") &&
              text.include?("Synthetic data cannot be mixed"),
              "management reporting policy: assurance propagation boundary missing")
        check(text.include?("Costing remains 0/52 verified and 0/52 calculable") &&
              text.include?("Commercial Milestone A remains `NOT_COMPLETE`"),
              "management reporting policy: fail-closed commercial state missing")
      rescue Errno::ENOENT => error
        @errors << "management reporting policy: cannot read artifact: #{error.message}"
      end

      def validate_operational_control_policy
        text = path(:operational_control_policy).read
        check(text.include?("INTERNAL_CONTROL_FOUNDATION_COMPLETE__APPLICATION_RUNTIME_NOT_AUTHORIZED_OR_CHANGED"),
              "operational control policy: exact implementation boundary missing")
        check(text.include?("**Actual controlled Operating Days assessed:** 0"),
              "operational control policy: zero-actual-operation statement missing")
        (1..6).each do |index|
          decision_id = format("AF-COM-DEC-OPS-%02d", index)
          check(text.include?(decision_id),
                "operational control policy: delegated decision #{decision_id} missing")
        end
        check(text.include?("2,000,000 VND") && text.include?("no tolerance is inferred"),
              "operational control policy: confirmed Cash boundary missing")
        check(text.include?("expected carried balance") &&
              text.include?("Any opening shortage") &&
              text.include?("outgoing actor, incoming actor, count, variance, reason and acknowledgement"),
              "operational control policy: opening/handover accountability missing")
        check(text.include?("refusal or disagreement escalates to the Owner") &&
              text.include?("Acknowledgement is not approval or Session close"),
              "operational control policy: handover disagreement boundary missing")
        check(text.include?("HELD_FROM_AUTHORITATIVE_REPORTING") &&
              text.include?("Closed totals never reopen or change"),
              "operational control policy: reconciliation/correction boundary missing")
        check(text.include?("speaker alert, screenshot, customer statement or acknowledgement is not settlement authority"),
              "operational control policy: manual bank evidence boundary missing")
        check(text.include?("Refund approval is Owner-only and distinct from execution") &&
              text.include?("it neither authorizes nor executes a Refund"),
              "operational control policy: Refund/cancellation separation missing")
        check(text.include?("No manual Price override") &&
              text.include?("Only the Owner issues an official report"),
              "operational control policy: Discount/report authority boundary missing")
        check(text.include?("No Cash capability assignment") &&
              text.include?("No external contact, procurement, spending, physical trial"),
              "operational control policy: deferred/external authority boundary missing")
        check(text.include?("Costing remains 0/52 verified and 0/52 calculable") &&
              text.include?("Commercial Milestone A remains `NOT_COMPLETE`"),
              "operational control policy: fail-closed commercial state missing")
      rescue Errno::ENOENT => error
        @errors << "operational control policy: cannot read artifact: #{error.message}"
      end

      def validate_professional_review_dossiers
        text = path(:professional_review_dossiers).read
        check(text.include?("REVIEW_DOSSIERS_READY__NO_REVIEW_COMMISSIONED_OR_PERFORMED"),
              "professional review dossiers: exact non-performance status missing")
        check(text.include?("**Professional conclusions received:** 0 of 7") &&
              text.include?("**Owner engagement decisions recorded:** 0 of 7"),
              "professional review dossiers: zero-conclusion/engagement boundary missing")
        (3..9).each do |index|
          dossier_id = format("AF-COM-QPI-DOS-%02d", index)
          check(text.scan(/`#{Regexp.escape(dossier_id)}`/).size >= 2,
                "professional review dossiers: #{dossier_id} is incomplete")
        end
        (1..7).each do |index|
          decision_id = format("AF-COM-DEC-PRF-%02d", index)
          check(text.include?(decision_id),
                "professional review dossiers: delegated decision #{decision_id} missing")
        end
        %w[
          QPI-WS-C02-07 QPI-WS-C04-06 QPI-WS-C04-07 QPI-WS-C04-08
          QPI-WS-C04-09 QPI-WS-C04-10 QPI-WS-RPT-01
        ].each do |dependency_id|
          check(text.include?(dependency_id),
                "professional review dossiers: dependency #{dependency_id} missing")
        end
        check(text.scan("BLOCKED_PROFESSIONAL_REVIEW").size >= 7,
              "professional review dossiers: seven blocked states not preserved")
        check(text.include?("The seven dossiers remain independent") &&
              text.include?("are not revived here"),
              "professional review dossiers: independence or scope-rebaseline boundary missing")
        check(text.include?("No dossier may be sent or commissioned") &&
              text.include?("REQUIRES_EXTERNAL_AUTHORIZATION"),
              "professional review dossiers: external authorization boundary missing")
        check(text.include?("Costing remains 0/52 verified and 0/52 calculable") &&
              text.include?("Commercial Milestone A remains `NOT_COMPLETE`"),
              "professional review dossiers: fail-closed commercial state missing")
      rescue Errno::ENOENT => error
        @errors << "professional review dossiers: cannot read artifact: #{error.message}"
      end

      def validate_readiness(readiness, costing)
        costing_by_key = costing.to_h { |row| [ [ row["product"], row["approved_variant"] ], row ] }
        readiness.each_with_index do |row, index|
          label = "readiness row #{index + 1}"
          source = costing_by_key[[ row["product"], row["variant"] ]]
          next @errors << "#{label}: no matching costing row" unless source

          expected_missing = source["buy_vs_make_decision"] == "MAKE_IN_HOUSE" ? MAKE_MISSING_INPUTS : BUY_MISSING_INPUTS
          check(row["row"] == (index + 1).to_s, "#{label}: row ordinal mismatch")
          check(row["source_evidence_references"] == source["public_candidate_evidence_references"], "#{label}: source reference mismatch")
          check(row["source_evidence_status"] == "PUBLIC_CANDIDATE_ONLY_NOT_ACCEPTED", "#{label}: source status mismatch")
          check(row["input_completeness"] == "INCOMPLETE_MISSING_REQUIRED_EVIDENCE", "#{label}: completeness mismatch")
          check(row["missing_required_inputs"] == expected_missing.join("|"), "#{label}: missing-input inventory mismatch")
          check(row["verification_status"] == source["verification_status"], "#{label}: verification mismatch")
          check(row["calculation_status"] == source["calculation_status"], "#{label}: calculation status mismatch")
          check(row["calculation_result"] == "NO_RESULT_MISSING_EVIDENCE", "#{label}: calculation result mismatch")
          %w[unit_cost_result_vnd gross_margin_amount_vnd gross_margin_percentage].each do |field|
            check(blank?(row[field]), "#{label}: #{field} must remain blank")
          end
          check(row["unresolved_dependency"] == source["blocking_inputs"], "#{label}: unresolved dependency mismatch")
          check(row["next_action"] == source["next_concrete_action"], "#{label}: next action mismatch")
          expected_reference = source["buy_vs_make_decision"] == "MAKE_IN_HOUSE" ?
            "Canonical MAKE CSV / #{row['product']} / #{row['variant']}" :
            "Canonical BUY CSV / #{row['product']} / #{row['variant']}"
          check(row["campaign_state"] == "BLOCKED_EXTERNAL_EVIDENCE",
                "#{label}: campaign state must remain blocked by external evidence")
          check(row["authoritative_input_reference"] == expected_reference,
                "#{label}: authoritative input reference mismatch")
          check(row["rounding_policy_status"] == "MANAGEMENT_REPORTING_SCOPE_NO_ACCOUNTING_TAX_GATE",
                "#{label}: management-reporting scope boundary mismatch")
          check(row["external_action_status"] == "NOT_PERFORMED_NOT_AUTHORIZED",
                "#{label}: external action must remain not performed and unauthorized")
        end
      end

      def validate_evidence_inventory(table)
        check(table.size == 77, "evidence inventory: expected 77 items")
        ids = table.map { |row| row["evidence_id"] }
        check(ids.uniq.size == ids.size, "evidence inventory: duplicate evidence ID")
        SCHEMAS.fetch(:evidence_inventory).each do |field|
          check(table.none? { |row| blank?(row[field]) }, "evidence inventory: #{field} contains a blank value")
        end
      end

      def validate_dependency_closure(table)
        ids = table.map { |row| row["dependency_id"] }
        check(ids == EXPECTED_DEPENDENCY_IDS,
              "dependency closure: exact dependency identity and order mismatch")
        check(table_claim_digest(table, SCHEMAS.fetch(:dependency_closure)) ==
              DEPENDENCY_CLOSURE_CONTENT_SHA256,
              "dependency closure: reviewed full-row content digest mismatch")
        check(table.map { |row| row["dependency_group"] }.tally == EXPECTED_DEPENDENCY_GROUP_COUNTS,
              "dependency closure: group counts mismatch")
        owner_rows = table.select { |row| row["campaign_state"] == "BLOCKED_OWNER_DECISION" }
        expected_owner_rows = OWNER_DECISION_DEPENDENCY_IDS + OPERATIONAL_ACTIVATION_DEPENDENCY_IDS
        check(owner_rows.map { |row| row["dependency_id"] } == expected_owner_rows,
              "dependency closure: exact Owner-decision dependency identity/order mismatch")
        check(owner_rows.first(OWNER_DECISION_DEPENDENCY_IDS.size).all? do |row|
          row["authoritative_package_reference"].to_s.include?("Owner Decision Closure and Evidence Intake Packet")
        end, "dependency closure: five Commercial Owner-decision rows must reference the consolidated packet")

        table.each_with_index do |row, index|
          label = "dependency closure row #{index + 1}"
          SCHEMAS.fetch(:dependency_closure).each do |field|
            check(!blank?(row[field]), "#{label}: #{field} is required")
          end
          check(DEPENDENCY_AUTHORIZATION_STATUSES.include?(row["current_authorization_status"]),
                "#{label}: unsupported authorization status")
          expected_status = if %w[QPI-CORE-OD-03 QPI-CORE-OD-04].include?(row["dependency_id"])
            "NOT_APPLICABLE_CURRENT_SCOPE"
          elsif row["dependency_id"] == "ECON-52"
            "BLOCKED_MISSING_ACCEPTED_EVIDENCE"
          elsif %w[BUY-CRO BUY-CHE BUY-BRO BUY-MUF].include?(row["dependency_id"])
            "INTERNAL_SPECIFICATION_DECIDED__EXTERNAL_ACTION_NOT_AUTHORIZED"
          elsif row["dependency_id"] == "PKG-ACQUISITION"
            "INTERNAL_SPECIFICATION_COMPLETE__ACQUISITION_NOT_AUTHORIZED"
          else
            "NOT_AUTHORIZED_PENDING_OWNER_DECISION"
          end
          check(row["current_authorization_status"] == expected_status,
                "#{label}: authorization status does not match dependency boundary")
          check(row["campaign_state"] == EXPECTED_DEPENDENCY_CAMPAIGN_STATES[row["dependency_id"]],
                "#{label}: campaign state does not match the exact blocker")
          check(row["decision_authority"] == DEPENDENCY_DECISION_AUTHORITIES[row["dependency_id"]],
                "#{label}: decision authority does not match the exact dependency boundary")
          expected_internal_state = if row["campaign_state"] == "OUT_OF_CURRENT_SCOPE"
            "CLOSED_WITH_SCOPE_DECISION"
          elsif OWNER_DECISION_DEPENDENCY_IDS.include?(row["dependency_id"])
            "INTERNAL_SPECIFICATION_COMPLETE__PUBLIC_EVIDENCE_RESEARCH_ONLY"
          elsif row["dependency_id"] == "MAKE-48"
            "INTERNAL_CANDIDATE_FOUNDATION_COMPLETE__EXTERNAL_EVIDENCE_REQUIRED"
          elsif row["dependency_id"] == "MGMT-REPORTING-DATA"
            "INTERNAL_ANALYTICAL_MODEL_COMPLETE__ACTUAL_DATA_EXTERNAL"
          elsif OPERATIONAL_ACTIVATION_DEPENDENCY_IDS.include?(row["dependency_id"])
            "INTERNAL_CONTROL_DESIGN_COMPLETE__RUNTIME_AUTHORIZATION_REQUIRED"
          elsif row["dependency_group"] == "QUALIFIED_PROFESSIONAL_CONCLUSIONS"
            "REVIEW_DOSSIER_READY__FACT_PACK_AND_AUTHORIZATION_REQUIRED"
          else
            "NO_CURRENT_INTERNAL_CLOSURE_STEP"
          end
          check(row["internal_work_can_proceed_independently"] == expected_internal_state,
                "#{label}: internal-work state does not match current scope")
          if row["dependency_id"] == "MGMT-REPORTING-DATA"
            check(row["authoritative_package_reference"].include?("Internal Management Reporting Policy") &&
                  row["authoritative_package_reference"].include?("Management Reporting Period Model"),
                  "#{label}: completed internal reporting model references missing")
          end
          expected_external_state = row["campaign_state"] == "OUT_OF_CURRENT_SCOPE" ?
            "NOT_PERFORMED_NOT_REQUIRED_CURRENT_SCOPE" : "NOT_PERFORMED_NOT_AUTHORIZED"
          check(row["external_action_status"] == expected_external_state,
                "#{label}: external action state does not match current scope")
        end
      end

      def validate_trial_checklist(table)
        check(table.size == 52, "trial checklist: expected 52 exact evidence checks")
        ids = table.map { |row| row["check_id"] }
        check(ids.uniq.size == ids.size, "trial checklist: duplicate check ID")
        check(table.map { |row| row["trial_id"] }.tally == { "R04" => 25, "R05" => 27 },
              "trial checklist: exact R04/R05 check counts mismatch")

        table.each_with_index do |row, index|
          label = "trial checklist row #{index + 1}"
          SCHEMAS.fetch(:trial_checklist).each do |field|
            check(!blank?(row[field]), "#{label}: #{field} is required")
          end
          check(row["check_id"].start_with?("#{row['trial_id']}-"),
                "#{label}: check identity does not match trial")
          check(row["product"] == "Cà phê muối" && row["variant"] == "Một cỡ",
                "#{label}: Product/Variant scope mismatch")
          check(row["channel"] == "NOT_APPLICABLE_RECIPE_TRIAL",
                "#{label}: trial channel boundary mismatch")
          check(
            %w[BLOCKED_EXTERNAL_EVIDENCE BLOCKED_OWNER_DECISION BLOCKED_PROFESSIONAL_REVIEW]
              .include?(row["campaign_state"]),
                "#{label}: unsupported campaign state")
          check(row["authorization_status"] == "NOT_AUTHORIZED_PENDING_OWNER_DECISION",
                "#{label}: trial execution must remain unauthorized")
          check(row["evidence_reference"] == "NONE_SUBMITTED" && row["result_status"] == "NOT_RECORDED",
                "#{label}: no trial evidence or result may be claimed")
        end

        expected_runs = %w[R04 R05].flat_map do |trial|
          (1..3).map { |repeat| format("CM-%<trial>s-01-R%<repeat>02d", trial: trial, repeat: repeat) }
        end
        actual_runs = table.filter_map do |row|
          row["run_id"] unless row["run_id"] == "NOT_APPLICABLE"
        end
        check(actual_runs == expected_runs, "trial checklist: exact run identity/order mismatch")
      end

      def validate_packaging_components(table)
        check(table.map { |row| row["component_profile_id"] } == PACKAGING_PROFILE_IDS,
              "packaging components: exact profile identity and order mismatch")
        table.each_with_index do |row, index|
          label = "packaging component row #{index + 1}"
          SCHEMAS.fetch(:packaging_components).each do |field|
            check(!blank?(row[field]), "#{label}: #{field} is required")
          end
          check(row["decision_id"] == "AF-COM-DEC-PKG-01", "#{label}: decision mapping mismatch")
          check(%w[DINE_IN TAKEAWAY].include?(row["channel"]), "#{label}: unsupported channel")
          check(row["component_profile_id"].end_with?(row["channel"].tr("_", "-")),
                "#{label}: profile identity and declared channel mismatch")
          check(row["per_sale_unit"] == "ONE_COMPLETE_SERVICE_SET", "#{label}: per-sale unit mismatch")
          check(row["specification_status"] ==
                "OWNER_DELEGATED_INTERNAL_SPECIFICATION__REQUIRES_PHYSICAL_VALIDATION",
                "#{label}: specification status mismatch")
          check(row["physical_validation_requirement"].include?("NOT_PERFORMED_NOT_AUTHORIZED"),
                "#{label}: physical-validation boundary missing")
          check(row["capacity_rule"].include?("remains pending"),
                "#{label}: non-fabricated capacity rule missing")
        end
      end

      def validate_packaging_specification(table, readiness, component_table)
        expected = readiness.flat_map do |row|
          %w[DINE_IN TAKEAWAY].map do |channel|
            ordinal = integer(row["row"], "packaging costing row")
            {
              id: ordinal.nil? ? "INVALID-#{channel}" : format("PKG-%03d-%s", ordinal, channel),
              costing_row: row["row"],
              product: row["product"],
              variant: row["variant"],
              channel: channel
            }
          end
        end
        check(table.size == 104, "packaging specification: expected 104 Product/Variant/channel rows")
        check(table.map { |row| row["packaging_requirement_id"] }.uniq.size == table.size,
              "packaging specification: duplicate requirement ID")
        profiles_by_id = component_table.to_h { |row| [ row["component_profile_id"], row ] }

        table.each_with_index do |row, index|
          label = "packaging specification row #{index + 1}"
          expected_row = expected[index]
          SCHEMAS.fetch(:packaging_specification).each do |field|
            check(!blank?(row[field]), "#{label}: #{field} is required")
          end
          unless expected_row
            @errors << "#{label}: no matching readiness-matrix scope"
            next
          end
          check(
            row.values_at("packaging_requirement_id", "costing_row", "product", "variant", "channel") ==
              expected_row.values_at(:id, :costing_row, :product, :variant, :channel),
            "#{label}: exact Product/Variant/channel mapping mismatch"
          )
          profile = profiles_by_id[row["component_profile_id"]]
          check(!profile.nil?,
                "#{label}: unknown component profile")
          check(profile && profile["applicable_products"].split("|").include?(row["product"]),
                "#{label}: Product is not applicable to component profile")
          expected_profile_channel = row["channel"].tr("_", "-")
          check(row["component_profile_id"].end_with?(expected_profile_channel),
                "#{label}: component profile channel mismatch")
          PACKAGING_SPECIFICATION_EXACT_VALUES.each do |field, expected_value|
            check(row[field] == expected_value, "#{label}: delegated specification boundary mismatch for #{field}")
          end
          PACKAGING_MISSING_EVIDENCE_FIELDS.each do |field|
            check(row[field] == "MISSING_INPUT", "#{label}: #{field} must remain MISSING_INPUT")
          end
          check(row["sample_inspection_acceptance"] == "NOT_PERFORMED_NOT_AUTHORIZED",
                "#{label}: no sample inspection or physical validation may be claimed")
        end

        specified_count = table.count do |row|
          row["specification_status"] ==
            "OWNER_DELEGATED_INTERNAL_SPECIFICATION__REQUIRES_PHYSICAL_VALIDATION"
        end
        check(specified_count == 104, "packaging specification: expected all 104 rows specified")
        specified_count
      end

      def validate_historical_minimal_packaging_specification
        text = path(:minimal_packaging_specification).read
        check(text.include?("HISTORICAL — SUPERSEDED FOR CURRENT INTERNAL SPECIFICATION SCOPE"),
              "minimal packaging specification: historical status notice missing")
        check(text.include?("Priority 1 `PKG-004-TAKEAWAY`, then Priority 2 `PKG-004-DINE_IN`"),
              "minimal packaging specification: historical approved priority missing")
        check(text.include?("NO_ACQUISITION_AUTHORITY") &&
              text.include?("NO_BUDGET_AUTHORITY") &&
              text.include?("NO_SUPPLIER_AUTHORITY") &&
              text.include?("NO_PURCHASING_AUTHORITY"),
              "minimal packaging specification: non-acquisition boundary missing")
        check(text.include?("NOT_QUALIFIED") && text.include?("NOT_COSTED") &&
              text.include?("NOT_PHYSICALLY_VALIDATED"),
              "minimal packaging specification: assurance limitations missing")
        check(text.include?("Commercial Milestone A remains `NOT_COMPLETE`") &&
              text.include?("actual verified costing remains `0/52`") &&
              text.include?("actual calculable costing remains `0/52`"),
              "minimal packaging specification: historical commercial status boundary missing")
      rescue Errno::ENOENT => error
        @errors << "minimal packaging specification: cannot read artifact: #{error.message}"
      end

      def validate_full_packaging_specification
        text = path(:full_packaging_specification).read
        check(text.include?("104/104") && text.include?("16 functional component profiles"),
              "full packaging specification: complete mapping counts missing")
        check(text.include?("0/104 physically validated") && text.include?("0/104 cost-verified"),
              "full packaging specification: external-evidence counts missing")
        check(text.include?("NO_ACQUISITION_AUTHORITY") &&
              text.include?("NO_PURCHASING_AUTHORITY") &&
              text.include?("NO_PHYSICAL_TEST_AUTHORITY"),
              "full packaging specification: non-execution boundary missing")
        check(text.include?("REQUIRES_PHYSICAL_VALIDATION") &&
              text.include?("REQUIRES_EXTERNAL_AUTHORIZATION"),
              "full packaging specification: evidence classifications missing")
        check(text.include?("Commercial Milestone A remains `NOT_COMPLETE`") &&
              text.include?("0/52 verified") && text.include?("0/52 calculable"),
              "full packaging specification: commercial status boundary missing")
      rescue Errno::ENOENT => error
        @errors << "full packaging specification: cannot read artifact: #{error.message}"
      end

      def validate_make_shared_components(table, readiness)
        expected = readiness.select { |row| row["buy_make"] == "MAKE_IN_HOUSE" }
        check(table.size == 48, "MAKE shared components: expected 48 exact MAKE rows")
        check(table.map { |row| row["make_row"] }.uniq.size == table.size,
              "MAKE shared components: duplicate MAKE row")

        table.each_with_index do |row, index|
          label = "MAKE shared components row #{index + 1}"
          source = expected[index]
          SCHEMAS.fetch(:make_shared_components).each do |field|
            check(!blank?(row[field]), "#{label}: #{field} is required")
          end
          unless source
            @errors << "#{label}: no matching MAKE readiness row"
            next
          end
          check(row.values_at("make_row", "product", "variant") ==
                source.values_at("row", "product", "variant"),
                "#{label}: exact MAKE identity/order mismatch")
          %w[shared_ingredient_analysis_status reusable_subrecipe_analysis_status].each do |field|
            check(row[field] == "NOT_IDENTIFIABLE_NO_ACCEPTED_RECIPE_BOM",
                  "#{label}: #{field} must remain non-identifiable")
          end
          check(row["approved_shared_component_ids"] == "NONE_APPROVED",
                "#{label}: no shared component may be claimed approved")
          check(row["accepted_evidence_reference"] == "NONE_ACCEPTED",
                "#{label}: no supporting evidence may be claimed accepted")
          check(row["variant_isolation_rule"] == "REQUIRED_NO_CROSS_VARIANT_REUSE",
                "#{label}: variant isolation must remain required")
          check(row["campaign_state"] == "BLOCKED_EXTERNAL_EVIDENCE",
                "#{label}: state must remain blocked by external evidence")
        end
      end

      def validate_independent_review_index(table)
        expected_ids = %w[CP3-E03 CP3-E04].flat_map do |review_id|
          REVIEW_INDEX_ITEM_STATES.keys.map { |item_id| "#{review_id}-#{item_id}" }
        end
        check(table.size == 20, "independent review index: expected 20 exact items")
        check(table.map { |row| row["index_item_id"] } == expected_ids,
              "independent review index: exact item identity/order mismatch")
        check(table.map { |row| row["review_id"] }.tally == { "CP3-E03" => 10, "CP3-E04" => 10 },
              "independent review index: review item counts mismatch")

        table.each_with_index do |row, index|
          label = "independent review index row #{index + 1}"
          SCHEMAS.fetch(:independent_review_index).each do |field|
            check(!blank?(row[field]), "#{label}: #{field} is required")
          end
          item_id = row["index_item_id"].to_s.sub(/\ACP3-E0[34]-/, "")
          check(row["index_item_id"].to_s.start_with?("#{row['review_id']}-"),
                "#{label}: review identity does not match index item")
          check(CAMPAIGN_TASK_STATES.include?(row["current_state"]),
                "#{label}: unsupported task state")
          check(row["current_state"] == REVIEW_INDEX_ITEM_STATES[item_id],
                "#{label}: current state does not match the exact evidence boundary")
          if item_id == "09-INDEPENDENCE"
            check(row["evidence_reference"] == "NO_REVIEWER_SELECTED",
                  "#{label}: no independent reviewer may be claimed")
          elsif item_id == "10-SIGNED-OUTPUT"
            check(row["evidence_reference"] == "NO_REVIEW_PERFORMED",
                  "#{label}: no signed review output may be claimed")
          end
        end
      end

      def validate_campaign_task_ledger(table)
        expected_ids = EXPECTED_CAMPAIGN_TASK_STATES.keys
        check(table.size == expected_ids.size, "campaign task ledger: expected 21 exact tasks")
        check(table.map { |row| row["task_id"] } == expected_ids,
              "campaign task ledger: exact task identity/order mismatch")

        table.each_with_index do |row, index|
          label = "campaign task ledger row #{index + 1}"
          SCHEMAS.fetch(:campaign_task_ledger).each do |field|
            check(!blank?(row[field]), "#{label}: #{field} is required")
          end
          check(CAMPAIGN_TASK_STATES.include?(row["task_state"]),
                "#{label}: unsupported task state")
          check(row["task_state"] == EXPECTED_CAMPAIGN_TASK_STATES[row["task_id"]],
                "#{label}: task state does not match the exact campaign boundary")
          next if row["task_id"] == "X-04"

          check(row["external_completion_effect"] == "NONE",
                "#{label}: internal completion must not imply external completion")
        end
        external = table.find { |row| row["task_id"] == "X-04" }
        check(external && external["verification_evidence"] == "No external action performed",
              "campaign task ledger: external activity must remain unperformed")
        check(external && external["external_completion_effect"] ==
              "WOULD_CLOSE_EXTERNAL_DEPENDENCIES_ONLY_WITH_VALID_EVIDENCE",
              "campaign task ledger: external completion boundary mismatch")
      end

      def validate_owner_decision_packet
        text = path(:owner_decision_packet).read
        check(text.include?("FIVE_OWNER_APPROVALS_RECORDED — NO_EXECUTION_AUTHORITY"),
              "Owner decision packet: exact non-authorizing decision state missing")

        owner_heading_pattern = /^## \d+\. `(#{OWNER_DECISION_DEPENDENCY_IDS.join("|")})` \/ `([^`]+)`$/
        owner_headings = text.scan(owner_heading_pattern)
        check(owner_headings.map(&:first) == OWNER_DECISION_DEPENDENCY_IDS,
              "Owner decision packet: exact unique ordered Owner-decision headings mismatch")

        OWNER_DECISION_CONTROLS.each do |dependency_id, control_id|
          section_pattern = /^## \d+\. `#{Regexp.escape(dependency_id)}` \/ `#{Regexp.escape(control_id)}`\n(.*?)(?=^## \d+\. |\z)/m
          sections = text.scan(section_pattern)
          check(sections.size == 1,
                "Owner decision packet: #{dependency_id} must have exactly one decision section")
          next unless sections.one?

          body = sections.first.first
          record_fields = body.lines.filter_map do |line|
            line[/\A(\d+\. \*\*[^*]+:\*\*)[ \t]+(?=\S)/, 1]
          end
          check(record_fields == OWNER_DECISION_RECORD_LABELS,
                "Owner decision packet: #{dependency_id} exact ordered nonblank ten-field record mismatch")
        end

        buy_form = extract_response_form(
          text,
          /^## 9\. One-response BUY decision form$(.*?)(?=^## 10\.)/m,
          "BUY response form"
        )
        validate_response_fields(buy_form, BUY_RESPONSE_FIELDS, "BUY response form")
        packaging_form = extract_response_form(
          text,
          /^## 10\. Packaging specification-only form$(.*?)(?=^## 11\.)/m,
          "packaging response form"
        )
        validate_response_fields(packaging_form, PACKAGING_RESPONSE_FIELDS, "packaging response form")
        check(text.include?("If any mandatory specification value is `UNKNOWN`, select `DEFER_SPECIFICATION`"),
              "Owner decision packet: unknown mandatory values must fail closed to deferral")
        check(text.include?("`CORE-OD-04` is not one of these five rows"),
              "Owner decision packet: CORE-OD-04 counting boundary missing")
        core_form = extract_response_form(
          text,
          /^### 11\.3 Future exact Owner response form$(.*?)(?=^## 12\.)/m,
          "CORE-OD-04 response form"
        )
        validate_response_fields(core_form, CORE_OD_04_RESPONSE_FIELDS, "CORE-OD-04 response form")
        check(core_form.include?("Decision: CORE-OD-04") &&
              core_form.include?("Readiness: READY_AFTER_ACCEPTED_QPI_01_AND_QPI_02") &&
              core_form.include?("This is a policy decision only. It does not authorize implementation"),
              "Owner decision packet: prerequisite-gated CORE-OD-04 response boundary missing")
        check(text.include?("All five dependency rows remain `BLOCKED_OWNER_DECISION`"),
              "Owner decision packet: unresolved Owner-decision boundary missing")
        check(text.include?("all 75 CE-03 controls remain unauthorized") &&
              text.include?("the four BUY `-01` controls recorded as `OWNER_DEFERRED_2026-12-02`") &&
              text.include?("the other 71 pending"),
              "Owner decision packet: CE-03 non-authorization boundary missing")
      end

      def validate_owner_decision_register(table)
        dossier_text = path(:owner_decision_dossiers).exist? ? path(:owner_decision_dossiers).read : ""
        check(table.map { |row| row["decision_id"] } == OWNER_DECISION_DEPENDENCY_IDS,
              "Owner decision register: exact decision identity and order mismatch")
        check(table.map { |row| row["decision_order"] } == %w[1 2 3 4 5],
              "Owner decision register: exact sequential order mismatch")

        table.each_with_index do |row, index|
          label = "Owner decision register row #{index + 1}"
          decision_id = row["decision_id"]
          SCHEMAS.fetch(:owner_decision_register).each do |field|
            check(!blank?(row[field]), "#{label}: #{field} is required")
          end
          check(row["canonical_product"] == OWNER_DECISION_CANONICAL_PRODUCTS[decision_id],
                "#{label}: canonical Product mapping mismatch")
          check(row["affected_costing_rows"] == OWNER_DECISION_COSTING_ROWS[decision_id],
                "#{label}: affected costing row mismatch")
          check(row["decision_status"] == OWNER_DECISION_APPROVED_STATUSES[decision_id],
                "#{label}: exact Owner-approved decision status mismatch")
          check(row["approved_outcome"] == OWNER_DECISION_APPROVED_OUTCOMES[decision_id],
                "#{label}: exact Owner-approved outcome mismatch")
          check(row["approval_date"] == "2026-12-02",
                "#{label}: approval date must be 2026-12-02")
          check(row["approval_provenance_note"] == OWNER_APPROVAL_PROVENANCE_NOTE,
                "#{label}: exact bounded approval provenance note mismatch")
          check(row["implementation_status"] == OWNER_DECISION_IMPLEMENTATION_STATUSES[decision_id],
                "#{label}: implementation status mismatch")
          check(row["preparation_state"] == "OWNER_APPROVAL_RECORDED",
                "#{label}: unsupported decision-preparation state")
          check(dossier_text.include?(row["exact_approval_wording"].to_s),
                "#{label}: exact approval wording must match its dossier")
          check(!row["authorization_boundaries"].include?("NO_OWNER_APPROVAL_RECORDED"),
                "#{label}: obsolete no-approval boundary must be removed")
          check(row["authorization_boundaries"].include?("NO_PROCUREMENT_AUTHORITY") &&
                row["authorization_boundaries"].include?("NO_EXTERNAL_ACTIVITY_AUTHORITY") &&
                row["authorization_boundaries"].include?("NO_PHYSICAL_TRIAL_AUTHORITY"),
                "#{label}: non-procurement and non-execution boundaries are required")
        end
      end

      def validate_owner_decision_dossiers
        text = path(:owner_decision_dossiers).read
        heading_pattern = /^## \d+\. `(#{OWNER_DECISION_DEPENDENCY_IDS.join("|")})` — (.+)$/
        headings = text.scan(heading_pattern)
        check(headings.map(&:first) == OWNER_DECISION_DEPENDENCY_IDS,
              "Owner decision dossiers: exact unique ordered decision headings mismatch")

        OWNER_DECISION_DEPENDENCY_IDS.each do |decision_id|
          section_pattern = /^## \d+\. `#{Regexp.escape(decision_id)}` — [^\n]+\n(.*?)(?=^## \d+\. `|^## 6\. Cross-decision|\z)/m
          sections = text.scan(section_pattern)
          check(sections.size == 1,
                "Owner decision dossiers: #{decision_id} must have exactly one dossier")
          next unless sections.one?

          labels = sections.first.first.scan(/^\*\*([^*]+)\*\*\s*$/).flatten
          check(labels == OWNER_DECISION_DOSSIER_LABELS,
                "Owner decision dossiers: #{decision_id} exact ordered field set mismatch")
        end

        check(text.include?("BUY-CHE` = `Cheesecake") &&
              text.include?("BUY-BRO` = `Brownie chocolate"),
              "Owner decision dossiers: canonical CHE/BRO mapping correction missing")
        check(text.include?("28 Products / 52 Product-Variant combinations / 48 MAKE / 4 BUY / 104 channel packaging rows"),
              "Owner decision dossiers: canonical cross-decision counts missing")
        check(text.include?("NO_PROCUREMENT_AUTHORITY") &&
              text.include?("NO_EXTERNAL_ACTIVITY_AUTHORITY") &&
              text.include?("NO_PHYSICAL_TRIAL_AUTHORITY"),
              "Owner decision dossiers: non-execution boundaries missing")
        check(text.include?("Commercial Milestone A remains `NOT_COMPLETE`"),
              "Owner decision dossiers: Milestone A non-completion boundary missing")
        approval_count = text.scan("OWNER_APPROVAL_RECORDED_2026_12_02").size
        check(approval_count == OWNER_DECISION_DEPENDENCY_IDS.size,
              "Owner decision dossiers: expected five exact approval records")
        check(text.include?("FIVE_OWNER_APPROVALS_RECORDED — IMPLEMENTATION_AND_EXECUTION_BOUNDED"),
              "Owner decision dossiers: exact bounded approval state missing")
        check(text.include?("No Owner identity, signature, approval channel or separate evidence reference was supplied or inferred."),
              "Owner decision dossiers: approval provenance limitation missing")
        check(!text.include?("NO_OWNER_APPROVAL_RECORDED"),
              "Owner decision dossiers: obsolete no-approval claim remains")
        { count: headings.size, approval_count: approval_count }.freeze
      rescue Errno::ENOENT => error
        @errors << "Owner decision dossiers: cannot read artifact: #{error.message}"
        { count: 0, approval_count: 0 }.freeze
      end

      def validate_scope_rebaseline
        executive = path(:executive_report).read
        owner = path(:owner_baseline).read
        workbook = path(:milestone_workbook).read
        gap_report = path(:gap_report).read
        core_od04 = path(:core_od04_paper).read
        packet = path(:owner_decision_packet).read

        check(executive.include?("COMMERCIAL_SCOPE_REBASELINE_2026_12_02"),
              "current Commercial scope re-baseline marker missing")
        check(executive.include?("net sales - COGS") &&
              executive.include?("cash receipts + bank-transfer receipts - net sales"),
              "management-reporting formulas missing or incomplete")
        check(executive.include?("never audited, statutory or after-tax profit") &&
              executive.include?("Any provisional input forces `INTERNAL_MANAGEMENT_ESTIMATE`"),
              "management-estimate non-accounting boundary missing")
        check(owner.include?("not professional accounting software") &&
              owner.include?("does not block the current Commercial Milestone A"),
              "Owner baseline does not record the current Commercial scope decision")
        check(workbook.scan(/^\| `CORE-OD-0[34]` \| `OUT_OF_CURRENT_SCOPE` \|/).size == 2,
              "Milestone workbook must preserve exactly two out-of-scope CORE rows")
        check(workbook.include?("Seven current-purpose packages remain `BLOCKED_PROFESSIONAL_REVIEW`; " \
                               "the two `CORE-OD-03/04` packages are dormant `OUT_OF_CURRENT_SCOPE`"),
              "Milestone workbook professional-review status is stale")
        check(workbook.include?("| B. Owner-gated decisions — not authorization-ready |") &&
              workbook.include?("None of these eleven rows is `READY_FOR_AUTHORIZATION` or execution-ready"),
              "Milestone workbook Owner-gated rows are falsely presented as ready")
        check(gap_report.include?("**Document status:** SUPERSEDED") &&
              gap_report.include?("2026-12-02 superseding scope notice"),
              "historical gap report supersession notice missing")
        check(core_od04.include?("OUT_OF_CURRENT_SCOPE — OWNER_DECISION_NOT_RECORDED") &&
              core_od04.include?("2026-12-02 scope notice"),
              "historical CORE-OD-04 status is not preserved as out of current scope")
        check(packet.include?("`CORE-OD-03/04` are `OUT_OF_CURRENT_SCOPE`"),
              "Owner packet does not reconcile the dormant CORE-OD-03/04 packages")
      end

      def validate_cross_workstream_reconciliation
        executive = path(:executive_report).read
        manifest = path(:execution_manifest).read
        inventory = path(:primary_source_inventory).read
        plan = path(:dependency_closure_plan).read
        workstreams = path(:workstream_register).read
        project_status = path(:project_status_register).read

        check(executive.include?("WORK_PACKAGES_A_I_INTERNAL_COMPLETE__EXTERNAL_DEPENDENCIES_REMAIN") &&
              manifest.include?("DELEGATED_CAMPAIGN_A_I_INTERNAL_WORK_COMPLETE__EXTERNAL_DEPENDENCIES_REMAIN") &&
              plan.include?("DELEGATED_CAMPAIGN_A_I_INTERNAL_WORK_COMPLETE__EXTERNAL_DEPENDENCIES_REMAIN"),
              "A-I reconciliation: exact internal-completion/external-dependency status mismatch")
        check(inventory.include?("Delegated Work Packages A–I are internally complete and reconciled"),
              "A-I reconciliation: primary-source inventory completion statement missing")
        check(plan.include?("single canonical model for every remaining task") &&
              plan.include?("AF-COM-DEC-REC-01") &&
              executive.include?("29-row canonical dependency model"),
              "A-I reconciliation: single canonical dependency-model precedence missing")
        check(plan.include?("All 75 CE-03 controls remain `NOT_AUTHORIZED`") &&
              plan.include?("four BUY `-01` controls record `OWNER_DEFERRED_2026-12-02`") &&
              plan.include?("the other 71 remain `PENDING_OWNER_DECISION`"),
              "A-I reconciliation: exact CE-03 deferred/pending state missing")
        current_work_packages = [
          "A — MAKE Recipe/BOM", "B — Ingredient evidence and cost scenarios", "C — BUY",
          "D — Packaging", "E — Practical validation program", "F — Management reporting",
          "G — Operational controls", "H — Professional review and governance",
          "I — Cross-workstream reconciliation"
        ]
        check(current_work_packages.all? { |label| plan.include?("| #{label} |") },
              "A-I reconciliation: current Work Package deliverable map is incomplete")
        check(workstreams.include?("29-row canonical dependency register") &&
              workstreams.include?("27 current dependency rows") &&
              workstreams.include?("six operational-control activation gates") &&
              project_status.include?("29-row canonical register contains 27 current dependencies") &&
              project_status.include?("including six operational-control activation gates"),
              "A-I reconciliation: canonical project/workstream status registers are stale")
        check(manifest.include?("all 104 Product/Variant/channel rows have internal functional requirements") &&
              executive.include?("All 104 Product/Variant/channel packaging rows are internally mapped"),
              "A-I reconciliation: current 104-row packaging state missing")
        check(executive.include?("Fifty-two bounded `OWNER_DELEGATED_DECISION` records") &&
              manifest.include?("Fifty-two delegated decisions are recorded") &&
              inventory.include?("52 later bounded internal decisions across A–I"),
              "A-I reconciliation: delegated-decision count/status mismatch")
        check(executive.include?("Commercial Milestone A remains **`NOT_COMPLETE`") &&
              manifest.include?("**Milestone A:** `NOT_COMPLETE`") &&
              inventory.include?("Milestone A completion") &&
              plan.include?("**Milestone A:** `NOT_COMPLETE`"),
              "A-I reconciliation: Milestone A non-completion boundary missing")
      rescue Errno::ENOENT => error
        @errors << "A-I reconciliation: cannot read artifact: #{error.message}"
      end

      def validate_post_merge_integration_status
        manifest = path(:execution_manifest).read
        project_status = path(:project_status_register).read
        exact_merge_metadata = [ PR_177_MERGE_SHA, PR_178_MERGE_SHA ]

        check(exact_merge_metadata.all? { |sha| manifest.include?(sha) && project_status.include?(sha) },
              "post-merge integration status: exact merged baseline metadata missing")
        check(manifest.include?("**Post-campaign integrated baseline:** `development` / `#{PR_178_MERGE_SHA}`") &&
              project_status.include?("synchronized `development` at `#{PR_178_MERGE_SHA}` after PR #178"),
              "post-merge integration status: current development baseline declaration missing")

        obsolete_current_lines = manifest.lines.grep(/^\*\*Current (?:delegated-campaign|stacked .+) branch:/)
        obsolete_dependency_claims = manifest.lines.grep(/depends on integration .*before a development-targeted PR is opened/)
        check(obsolete_current_lines.empty? && obsolete_dependency_claims.empty?,
              "post-merge integration status: obsolete pending-integration declaration remains")
      rescue Errno::ENOENT => error
        @errors << "post-merge integration status: cannot read artifact: #{error.message}"
      end

      def extract_response_form(text, section_pattern, label)
        sections = text.scan(section_pattern)
        check(sections.size == 1, "Owner decision packet: #{label} section missing or duplicated")
        return "" unless sections.one?

        forms = sections.first.first.scan(/^```text\n(.*?)^```$/m)
        check(forms.size == 1, "Owner decision packet: #{label} code block missing or duplicated")
        forms.one? ? forms.first.first : ""
      end

      def validate_response_fields(form, expected_fields, label)
        observed_fields = form.lines.filter_map do |line|
          line[/\A([^:\n]+:)[ \t]+(?=\S)/, 1]
        end
        check(observed_fields == expected_fields,
              "Owner decision packet: #{label} exact ordered nonblank field set mismatch")
      end

      def validate_evidence_intake(table, ce03_metrics)
        ids = table.map { |row| row["evidence_id"] }
        rows_by_id = table.to_h { |row| [ row["evidence_id"], row ] }
        check(ids.compact.uniq.size == ids.compact.size, "evidence intake: duplicate evidence ID")
        table.each_with_index do |row, index|
          label = "evidence intake row #{index + 1}"
          %w[evidence_id gap_id lane_id claim evidence_class provider_or_attester provider_authority_basis original_source_location version disposition disposition_reason recording_status].each do |field|
            check(!blank?(row[field]), "#{label}: #{field} is required")
          end
          disposition = row["disposition"]
          recording_status = row["recording_status"]
          check(EVIDENCE_DISPOSITIONS.include?(disposition), "#{label}: invalid disposition")
          check(EVIDENCE_RECORDING_STATUSES.include?(recording_status), "#{label}: invalid recording status")

          if REVIEWED_EVIDENCE_DISPOSITIONS.include?(disposition)
            check(!blank?(row["reviewer"]) && valid_iso_date?(row["review_date"]),
                  "#{label}: reviewed evidence requires reviewer and ISO review date")
          end

          if disposition == "ACCEPTED"
            ACCEPTED_PROVENANCE_FIELDS.each do |field|
              check(!blank?(row[field]), "#{label}: accepted evidence requires #{field}")
            end
            check(valid_iso_date?(row["event_date"]), "#{label}: accepted evidence requires an ISO event date")
            check(valid_iso_date?(row["received_date"]), "#{label}: accepted evidence requires an ISO received date")
            check(row["sha256_digest"].to_s.match?(/\A[0-9a-f]{64}\z/i),
                  "#{label}: accepted evidence requires a SHA-256 digest")
            check(%w[ORIGINAL NORMALIZED].include?(row["original_or_normalized"]),
                  "#{label}: accepted evidence must identify ORIGINAL or NORMALIZED")
            if row["original_or_normalized"] == "NORMALIZED"
              check(!blank?(row["normalization_method"]),
                    "#{label}: normalized accepted evidence requires a normalization method")
            end
            if row["version"].to_s != "1"
              check(!blank?(row["supersedes_evidence_id"]),
                    "#{label}: accepted evidence after version 1 requires a supersedes link")
            end
          end

          if recording_status == "RECORDED"
            check(disposition == "ACCEPTED", "#{label}: only accepted evidence may be recorded")
            %w[canonical_destination_reference recording_ballot_id change_history_reference].each do |field|
              check(!blank?(row[field]), "#{label}: recorded evidence requires #{field}")
            end
            check(ce03_metrics.fetch(:ids).include?(row["recording_ballot_id"]),
                  "#{label}: recording ballot must be an exact existing CE-03 control")
            check(ce03_metrics.fetch(:authorized_ids).include?(row["recording_ballot_id"]),
                  "#{label}: current CE-03 baseline authorizes no canonical recording")
          elsif recording_status == "NOT_RECORDED"
            %w[canonical_destination_reference recording_ballot_id change_history_reference].each do |field|
              check(blank?(row[field]), "#{label}: #{field} must remain blank until separately authorized recording")
            end
          end
        end

        table.each_with_index do |row, index|
          label = "evidence intake row #{index + 1}"
          {
            "supersedes_evidence_id" => "superseded_by_evidence_id",
            "superseded_by_evidence_id" => "supersedes_evidence_id"
          }.each do |link_field, reciprocal_field|
            linked_id = row[link_field]
            next if blank?(linked_id)

            check(linked_id != row["evidence_id"], "#{label}: #{link_field} cannot self-reference")
            linked_row = rows_by_id[linked_id]
            check(!linked_row.nil?, "#{label}: #{link_field} must reference an intake row")
            check(linked_row.nil? || linked_row[reciprocal_field] == row["evidence_id"],
                  "#{label}: #{link_field} requires reciprocal supersession linkage")
          end
        end
      end

      def validate_gap_register
        text = path(:gap_report).read
        master = markdown_table_rows(text, /## 4\. Master.*?\n(.*?)(?=\n### 4\.1)/m)
        final = markdown_table_rows(text, /### 4\.1 .*?\n(.*?)(?=\n### 4\.2)/m)
        master_ids = master.map { |cells| strip_code(cells.fetch(0)) }
        final_ids = final.map { |cells| strip_code(cells.fetch(0)) }
        class_counts = master.map { |cells| strip_code(cells.fetch(2)) }.tally

        check(master_ids.size == 32 && master_ids.uniq.size == 32, "gap register: expected 32 unique master rows")
        check(final_ids.size == 32 && final_ids.uniq.size == 32, "gap register: expected 32 unique disposition rows")
        check(master_ids == final_ids, "gap register: master/disposition row order or identity mismatch")
        check(class_counts == EXPECTED_GAP_CLASS_COUNTS, "gap register: classification arithmetic mismatch")
        check(master.all? { |cells| cells.size == 8 && cells.none? { |cell| blank?(cell) } },
              "gap register: master row completeness mismatch")
        check(final.all? { |cells| cells.size == 6 && cells.none? { |cell| blank?(cell) } },
              "gap register: final disposition row completeness mismatch")
        { count: master_ids.size, class_counts: class_counts.freeze }.freeze
      end

      def validate_ce03
        text = path(:ce03).read
        section3 = text[/## 3\..*?(?=\n## 4\.)/m]
        section4 = text[/## 4\..*?(?=\n## 5\.)/m]
        ids = section3 ? section3.scan(/^\| `(CE03-[^`]+)` \|/).flatten : []
        control_patterns = section4 ? section4.scan(/^\| `(CE03-[^`]+)`/).flatten : []
        control_ids = control_patterns.flat_map { |pattern| expand_control_id(pattern) }
        ballot_lines = section3 ? section3.lines.grep(/^\| `CE03-/) : []
        packaging_recording_ids = %w[CE03-PKG-01R CE03-PKG-02R CE03-PKG-03R]
        owner_deferred_buy_ids = %w[
          CE03-BUY-CRO-01 CE03-BUY-CHE-01 CE03-BUY-BRO-01 CE03-BUY-MUF-01
        ]

        check(ids.size == 75 && ids.uniq.size == 75, "CE-03: expected 75 unique ballots")
        check(control_patterns.size == control_patterns.uniq.size, "CE-03: duplicate control pattern")
        check(control_ids.size == 75 && control_ids.uniq.size == 75, "CE-03: expected 75 unique controls")
        check(control_ids.sort == ids.sort, "CE-03: decision/control parity mismatch")
        check(ballot_lines.all? { |line| line.include?("`NOT_AUTHORIZED`") },
              "CE-03: every ballot must remain unauthorized")
        owner_deferred_buy_ids.each do |id|
          line = ballot_lines.find { |candidate| candidate.start_with?("| `#{id}` |") }
          check(line&.include?("`OWNER_DEFERRED_2026-12-02`"),
                "CE-03: #{id} must record the exact Owner deferral")
        end
        pending_lines = ballot_lines.reject do |line|
          owner_deferred_buy_ids.any? { |id| line.start_with?("| `#{id}` |") }
        end
        check(pending_lines.size == 71 && pending_lines.all? { |line| line.include?("`PENDING_OWNER_DECISION`") },
              "CE-03: the other 71 ballots must remain pending")
        packaging_recording_ids.each do |id|
          check(ids.count(id) == 1, "CE-03: #{id} must appear exactly once in the decision register")
          check(text.scan(/^\| `#{Regexp.escape(id)}` \|/).size == 2, "CE-03: #{id} must have paired decision/control rows")
          decision_line = ballot_lines.find { |line| line.start_with?("| `#{id}` |") }
          check(decision_line&.include?("Gap 30 / documentation governance"),
                "CE-03: #{id} must remain a documentation-governance recording control")
        end
        authorized_ids = ballot_lines.filter_map do |line|
          next unless line.include?("`AUTHORIZED`") && line.include?("`APPROVED`")

          line[/^\| `(CE03-[^`]+)` \|/, 1]
        end
        {
          count: ids.size,
          ids: ids.freeze,
          authorized_ids: authorized_ids.freeze,
          owner_deferred_buy_count: owner_deferred_buy_ids.count do |id|
            ballot_lines.any? do |line|
              line.start_with?("| `#{id}` |") && line.include?("`OWNER_DEFERRED_2026-12-02`")
            end
          end
        }.freeze
      end

      def artifact_digests
        FILES.to_h do |key, relative|
          [ key, Digest::SHA256.file(@root.join(relative)).hexdigest.freeze ]
        end.freeze
      end

      def table_claim_digest(table, fields)
        payload = table.map do |row|
          fields.map { |field| row[field] }.join("\0")
        end.join("\n")
        Digest::SHA256.hexdigest(payload)
      end

      def ingredient_market_source_rows
        text = path(:ingredient_supplier_research).read
        section = text[/## 4\. Public ingredient price comparison\n.*?\n\nThese listings/m]
        return [] unless section

        source_urls = text.scan(/^\| (SRC-\d+) \| \[[^\]]+\]\(([^)]+)\) \|/).to_h
        lines = section.lines.select { |line| line.start_with?("| ") }
        lines.drop(1).map.with_index do |line, index|
          cells = markdown_cells(line)
          next [] unless cells.size == 8

          family, identity, package, price, normalized, availability, source_id, evidence = cells
          [
            format("ING-MKT-%03d", index + 1), family, identity, package, price, normalized,
            availability, source_id, source_urls[source_id], strip_code(evidence)
          ]
        end
      rescue Errno::ENOENT
        []
      end

      def normalized_reference_values(text)
        text.scan(/([\d,]+(?:\.\d+)?)\/(kg|L)/).map do |amount, _unit|
          Float(amount.delete(",")) / 1000
        end
      end

      def expand_control_id(pattern)
        match = pattern.match(/\A(.*)\{([^}]+)\}(.*)\z/)
        return [ pattern ] unless match

        match[2].split(",").map { |value| "#{match[1]}#{value}#{match[3]}" }
      end

      def assert_exact_keys(label, items, expected_keys)
        actual = items.map { |item| key(item) }
        check(actual.size == actual.uniq.size, "#{label}: duplicate Product/Variant key")
        check(actual.sort == expected_keys.sort, "#{label}: exact Product/Variant inventory mismatch")
      end

      def markdown_table_rows(text, pattern)
        section = text[pattern, 1]
        return [] unless section

        section.lines.filter_map do |line|
          next unless line.start_with?("|")
          next if line.include?("Existing reference / gap") || line.include?("Atomic gap |")

          cells = markdown_cells(line)
          next if cells.all? { |cell| cell.match?(/\A:?-+:?\z/) }

          cells unless cells.empty?
        end
      end

      def markdown_cells(line)
        line.strip.split("|", -1)[1...-1].map(&:strip)
      end

      def strip_code(value)
        value.gsub(/\A`|`\z/, "")
      end

      def key(item)
        [ item.fetch(:product), item.fetch(:variant) ]
      end

      def integer(value, name)
        Integer(value, 10)
      rescue ArgumentError, TypeError
        @errors << "#{name}: must be an integer"
        nil
      end

      def valid_iso_date?(value)
        return false if blank?(value)

        Date.iso8601(value)
        true
      rescue Date::Error
        false
      end

      def blank?(value)
        value.nil? || value.strip.empty?
      end

      def check(condition, message)
        @errors << message unless condition
      end

      def fail!
        raise ProgramAuditFailure, @errors.map { |error| "- #{error}" }.join("\n")
      end

      def path(key)
        @root.join(FILES.fetch(key))
      end
    end
  end
end
