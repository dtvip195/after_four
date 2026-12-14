import { apiRequest } from "@/lib/api-client"
import { array, boolean, envelope, integer, oneOf, optionalString, record, resource, string } from "@/lib/contract-decoder"
import { sensitiveCommandHeaders } from "@/features/pos/lib/action-step-up"

import type {
  InventoryCostReport,
  InventoryCostTrend,
  InventoryMaterial,
  InventoryMovement,
  InventoryPosition,
  InventoryReceipt,
  InventoryRecipe,
  InventoryStocktake,
  InventorySupplier,
  InventoryWasteEvent,
  InventoryWorkspace,
  ProductCostVisibility,
  RecipeComponent,
  RecipeStandardCost,
} from "@/features/inventory/types/inventory"

type CommandOptions = { idempotencyKey: string; version?: number }
type JsonInput = Record<string, unknown>
type IntentInput = Record<string, string | number | boolean | null>

const materialKinds = ["ingredient", "buy_finished", "packaging"] as const
const materialBaseUnits = ["g", "ml", "each"] as const
const recipeStatuses = ["draft", "submitted", "approved", "effective", "superseded", "withdrawn", "rejected"] as const
const inventoryPositionStates = ["not_initialized", "zero", "unvalued", "valued"] as const
const valuationStatuses = ["valued", "unvalued"] as const
const stocktakeStatuses = ["counted", "posted"] as const

function commandHeaders(options: CommandOptions) {
  const result: Record<string, string> = { "Idempotency-Key": options.idempotencyKey }
  if (options.version !== undefined) result["If-Match"] = `"v${options.version}"`
  return result
}

function decodeMaterial(value: unknown): InventoryMaterial {
  const item = record(value)
  return {
    id: string(item.id), version: integer(item.version), code: string(item.code), name: string(item.name),
    materialKind: oneOf(item.material_kind, materialKinds),
    category: string(item.category), baseUnit: oneOf(item.base_unit, materialBaseUnits),
    purchaseUnit: string(item.purchase_unit), purchaseToBaseFactor: string(item.purchase_to_base_factor),
    active: boolean(item.active), provenanceClassification: string(item.provenance_classification),
    provenanceReference: string(item.provenance_reference),
  }
}

function decodeSupplier(value: unknown): InventorySupplier {
  const item = record(value)
  return {
    id: string(item.id), version: integer(item.version), code: string(item.code), name: string(item.name),
    provenanceClassification: string(item.provenance_classification),
    documentReference: optionalString(item.document_reference), active: boolean(item.active),
  }
}

function decodeComponent(value: unknown): RecipeComponent {
  const item = record(value)
  return {
    id: string(item.id), materialId: string(item.material_id), quantity: string(item.quantity),
    unit: string(item.unit), baseQuantity: string(item.base_quantity), baseUnit: string(item.base_unit),
  }
}

function decodeRecipe(value: unknown): InventoryRecipe {
  const item = record(value)
  return {
    id: string(item.id), version: integer(item.version), catalogVariantId: string(item.catalog_variant_id),
    versionNumber: integer(item.version_number), status: oneOf(item.status, recipeStatuses),
    yieldQuantity: string(item.yield_quantity), yieldUnit: string(item.yield_unit),
    servingsYield: string(item.servings_yield), evidenceReference: string(item.evidence_reference),
    components: array(item.components).map(decodeComponent), effectiveAt: optionalString(item.effective_at),
  }
}

function decodePosition(value: unknown): InventoryPosition {
  const item = record(value)
  return {
    id: string(item.id), materialId: string(item.material_id), materialCode: string(item.material_code),
    materialName: string(item.material_name), quantity: string(item.quantity), baseUnit: string(item.base_unit),
    averageUnitCostVnd: optionalString(item.average_unit_cost_vnd),
    state: oneOf(item.state, inventoryPositionStates), movementSequence: integer(item.movement_sequence),
    version: integer(item.version),
  }
}

function decodeMovement(value: unknown): InventoryMovement {
  const item = record(value)
  return {
    id: string(item.id), materialId: string(item.material_id), sequenceNumber: integer(item.sequence_number),
    movementType: string(item.movement_type), quantityDelta: string(item.quantity_delta),
    baseUnit: string(item.base_unit), balanceAfter: string(item.balance_after),
    totalCostVnd: optionalString(item.total_cost_vnd),
    valuationStatus: oneOf(item.valuation_status, valuationStatuses),
    sourceType: string(item.source_type), sourceId: string(item.source_id), effectiveAt: string(item.effective_at),
  }
}

function decodeReceipt(value: unknown): InventoryReceipt {
  const item = record(value)
  return {
    id: string(item.id), supplierId: string(item.supplier_id), status: string(item.status),
    receivedAt: string(item.received_at), postedAt: string(item.posted_at),
    lines: array(item.lines).map((entry) => {
      const line = record(entry)
      return { materialId: string(line.material_id), normalizedBaseQuantity: string(line.normalized_base_quantity),
        baseUnit: string(line.base_unit), actualTotalCostVnd: optionalString(line.actual_total_cost_vnd) }
    }),
  }
}

function decodeStocktake(value: unknown): InventoryStocktake {
  const item = record(value)
  return {
    id: string(item.id), version: integer(item.version), status: oneOf(item.status, stocktakeStatuses),
    countedAt: string(item.counted_at), postedAt: optionalString(item.posted_at), reason: optionalString(item.reason),
    lines: array(item.lines).map((entry) => {
      const line = record(entry)
      return { materialId: string(line.material_id), bookQuantity: optionalString(line.book_quantity),
        physicalQuantity: string(line.physical_quantity), varianceQuantity: optionalString(line.variance_quantity),
        baseUnit: string(line.base_unit) }
    }),
  }
}

function decodeWaste(value: unknown): InventoryWasteEvent {
  const item = record(value)
  return {
    id: string(item.id), materialId: string(item.material_id), reasonCode: string(item.reason_code),
    explanation: string(item.explanation), quantity: string(item.quantity), baseUnit: string(item.base_unit),
    occurredAt: string(item.occurred_at),
  }
}

function decodeWorkspace(value: unknown): InventoryWorkspace {
  const item = resource(envelope(value).data, "inventory_workspace")
  const source = record(item.attributes.source_truth)
  return {
    materials: array(item.attributes.materials).map(decodeMaterial),
    suppliers: array(item.attributes.suppliers).map(decodeSupplier),
    recipes: array(item.attributes.recipes).map(decodeRecipe),
    positions: array(item.attributes.positions).map(decodePosition),
    movements: array(item.attributes.movements).map(decodeMovement),
    movementPage: {
      limit: integer(record(item.attributes.movement_page).limit),
      nextCursor: optionalString(record(item.attributes.movement_page).next_cursor),
    },
    receipts: array(item.attributes.receipts).map(decodeReceipt),
    stocktakes: array(item.attributes.stocktakes).map(decodeStocktake),
    wasteEvents: array(item.attributes.waste_events).map(decodeWaste),
    sourceTruth: {
      recipeCandidatesImported: boolean(source.recipe_candidates_imported),
      actualOpeningStockPresent: boolean(source.actual_opening_stock_present),
      valuationMethod: string(source.valuation_method), managementOnly: boolean(source.management_only),
    },
  }
}

function decodeStandardCost(value: unknown): RecipeStandardCost {
  const item = record(value)
  return {
    recipeVersionId: string(item.recipe_version_id), catalogVariantId: string(item.catalog_variant_id),
    versionNumber: integer(item.version_number), standardCostPerServingVnd: optionalString(item.standard_cost_per_serving_vnd),
    assurance: string(item.assurance),
  }
}

function decodeProductCost(value: unknown): ProductCostVisibility {
  const item = record(value)
  return {
    catalogVariantId: string(item.catalog_variant_id),
    grossSalesVnd: optionalString(item.gross_sales_vnd),
    allocatedSuccessfulRefundsVnd: optionalString(item.allocated_successful_refunds_vnd),
    netSalesVnd: optionalString(item.net_sales_vnd),
    actualConsumptionCostVnd: optionalString(item.actual_consumption_cost_vnd),
    managementMarginVnd: optionalString(item.management_margin_vnd),
    assurance: string(item.assurance),
    sourceOrderItemCount: integer(item.source_order_item_count),
    consumptionCount: integer(item.consumption_count),
  }
}

function decodeCostTrend(value: unknown): InventoryCostTrend {
  const item = record(value)
  return {
    date: string(item.date),
    actualConsumptionCostVnd: optionalString(item.actual_consumption_cost_vnd),
    actualConsumptionAssurance: string(item.actual_consumption_assurance),
    wasteCostVnd: optionalString(item.waste_cost_vnd),
    wasteCostAssurance: string(item.waste_cost_assurance),
  }
}

function decodeCostReport(value: unknown): InventoryCostReport {
  const item = resource(envelope(value).data, "inventory_cost_report")
  return {
    valuationMethod: string(item.attributes.valuation_method),
    inventoryValueVnd: optionalString(item.attributes.inventory_value_vnd),
    inventoryValueAssurance: string(item.attributes.inventory_value_assurance),
    actualConsumptionCostVnd: optionalString(item.attributes.actual_consumption_cost_vnd),
    actualConsumptionAssurance: string(item.attributes.actual_consumption_assurance),
    wasteCostVnd: optionalString(item.attributes.waste_cost_vnd),
    wasteCostAssurance: string(item.attributes.waste_cost_assurance),
    recipeStandardCosts: array(item.attributes.recipe_standard_costs).map(decodeStandardCost),
    grossSalesVnd: optionalString(item.attributes.gross_sales_vnd),
    allocatedSuccessfulRefundsVnd: optionalString(item.attributes.allocated_successful_refunds_vnd),
    netSalesVnd: optionalString(item.attributes.net_sales_vnd),
    salesAssurance: string(item.attributes.sales_assurance),
    salesReason: string(item.attributes.sales_reason),
    managementMarginVnd: optionalString(item.attributes.management_margin_vnd),
    managementMarginAssurance: string(item.attributes.management_margin_assurance),
    managementMarginReason: string(item.attributes.management_margin_reason),
    managementContributionAfterWasteVnd: optionalString(item.attributes.management_contribution_after_waste_vnd),
    managementContributionAssurance: string(item.attributes.management_contribution_assurance),
    productCostVisibility: array(item.attributes.product_cost_visibility).map(decodeProductCost),
    costTrend: array(item.attributes.cost_trend).map(decodeCostTrend),
  }
}

async function readInventory(branchId: string, signal?: AbortSignal, movementCursor?: string) {
  const query = new URLSearchParams()
  query.set("movement_limit", "50")
  if (movementCursor) query.set("movement_cursor", movementCursor)
  return decodeWorkspace(await apiRequest(`/api/v1/branches/${branchId}/inventory?${query}`, { signal }))
}

async function readInventoryCostReport(branchId: string, signal?: AbortSignal) {
  return decodeCostReport(await apiRequest(`/api/v1/branches/${branchId}/inventory/cost-report`, { signal }))
}

async function createResource(branchId: string, path: string, input: JsonInput, options: CommandOptions) {
  return apiRequest(`/api/v1/branches/${branchId}/inventory/${path}`, {
    method: "POST", csrf: true, headers: commandHeaders(options), body: { data: input },
  })
}

function createMaterial(branchId: string, input: JsonInput, options: CommandOptions) {
  return createResource(branchId, "materials", input, options)
}

function createSupplier(branchId: string, input: JsonInput, options: CommandOptions) {
  return createResource(branchId, "suppliers", input, options)
}

function createRecipe(branchId: string, input: JsonInput, options: CommandOptions) {
  return createResource(branchId, "recipes", input, options)
}

function receiveGoods(branchId: string, input: JsonInput, options: CommandOptions) {
  return createResource(branchId, "receipts", input, options)
}

function createStocktake(branchId: string, input: JsonInput, options: CommandOptions) {
  return createResource(branchId, "stocktakes", input, options)
}

function recordWaste(branchId: string, input: JsonInput, options: CommandOptions) {
  return createResource(branchId, "waste-events", input, options)
}

async function transitionRecipe(
  branchId: string,
  recipe: InventoryRecipe,
  transition: "submissions" | "approvals" | "activations",
  input: IntentInput,
  options: CommandOptions,
) {
  const decision = transition === "submissions" ? "submit" : transition === "approvals" ? "approve" : "activate"
  const headers = transition === "submissions"
    ? commandHeaders({ ...options, version: recipe.version })
    : {
      ...(await sensitiveCommandHeaders(branchId, "pos.inventory.approve", {
        resource_type: "inventory_recipe_version", resource_reference: recipe.id,
        approval_decision: decision, attributes: input,
      }, options.idempotencyKey)),
      "If-Match": `"v${recipe.version}"`,
    }
  return apiRequest(`/api/v1/branches/${branchId}/inventory/recipes/${recipe.id}/${transition}`, {
    method: "POST", csrf: true, headers, body: { data: input },
  })
}

async function postStocktake(branchId: string, stocktake: InventoryStocktake, reason: string, options: CommandOptions) {
  const input = { reason }
  const headers = {
    ...(await sensitiveCommandHeaders(branchId, "pos.inventory.approve", {
      resource_type: "inventory_stocktake", resource_reference: stocktake.id,
      approval_decision: "post", attributes: input,
    }, options.idempotencyKey)),
    "If-Match": `"v${stocktake.version}"`,
  }
  return apiRequest(`/api/v1/branches/${branchId}/inventory/stocktakes/${stocktake.id}/postings`, {
    method: "POST", csrf: true, headers, body: { data: input },
  })
}

export {
  createMaterial,
  createRecipe,
  createStocktake,
  createSupplier,
  postStocktake,
  readInventory,
  readInventoryCostReport,
  receiveGoods,
  recordWaste,
  transitionRecipe,
}
