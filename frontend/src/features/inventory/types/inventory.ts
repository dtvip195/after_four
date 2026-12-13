type InventoryMaterial = {
  id: string
  version: number
  code: string
  name: string
  materialKind: "ingredient" | "buy_finished" | "packaging"
  category: string
  baseUnit: "g" | "ml" | "each"
  purchaseUnit: string
  purchaseToBaseFactor: string
  active: boolean
  provenanceClassification: string
  provenanceReference: string
}

type InventorySupplier = {
  id: string
  version: number
  code: string
  name: string
  provenanceClassification: string
  documentReference: string | null
  active: boolean
}

type RecipeComponent = {
  id: string
  materialId: string
  quantity: string
  unit: string
  baseQuantity: string
  baseUnit: string
}

type InventoryRecipe = {
  id: string
  version: number
  catalogVariantId: string
  versionNumber: number
  status: "draft" | "submitted" | "approved" | "effective" | "superseded" | "withdrawn" | "rejected"
  yieldQuantity: string
  yieldUnit: string
  servingsYield: string
  evidenceReference: string
  components: RecipeComponent[]
  effectiveAt: string | null
}

type InventoryPosition = {
  id: string
  materialId: string
  materialCode: string
  materialName: string
  quantity: string
  baseUnit: string
  averageUnitCostVnd: string | null
  state: "not_initialized" | "zero" | "unvalued" | "valued"
  movementSequence: number
  version: number
}

type InventoryMovement = {
  id: string
  materialId: string
  sequenceNumber: number
  movementType: string
  quantityDelta: string
  baseUnit: string
  balanceAfter: string
  totalCostVnd: string | null
  valuationStatus: "valued" | "unvalued"
  sourceType: string
  sourceId: string
  effectiveAt: string
}

type InventoryReceipt = {
  id: string
  supplierId: string
  status: string
  receivedAt: string
  postedAt: string
  lines: Array<{ materialId: string; normalizedBaseQuantity: string; baseUnit: string; actualTotalCostVnd: string | null }>
}

type InventoryStocktake = {
  id: string
  version: number
  status: "counted" | "posted"
  countedAt: string
  postedAt: string | null
  reason: string | null
  lines: Array<{
    materialId: string
    bookQuantity: string | null
    physicalQuantity: string
    varianceQuantity: string | null
    baseUnit: string
  }>
}

type InventoryWasteEvent = {
  id: string
  materialId: string
  reasonCode: string
  explanation: string
  quantity: string
  baseUnit: string
  occurredAt: string
}

type InventoryWorkspace = {
  materials: InventoryMaterial[]
  suppliers: InventorySupplier[]
  recipes: InventoryRecipe[]
  positions: InventoryPosition[]
  movements: InventoryMovement[]
  movementPage: { limit: number; nextCursor: string | null }
  receipts: InventoryReceipt[]
  stocktakes: InventoryStocktake[]
  wasteEvents: InventoryWasteEvent[]
  sourceTruth: {
    recipeCandidatesImported: boolean
    actualOpeningStockPresent: boolean
    valuationMethod: string
    managementOnly: boolean
  }
}

type RecipeStandardCost = {
  recipeVersionId: string
  catalogVariantId: string
  versionNumber: number
  standardCostPerServingVnd: string | null
  assurance: string
}

type ProductCostVisibility = {
  catalogVariantId: string
  grossSalesVnd: string | null
  allocatedSuccessfulRefundsVnd: string | null
  netSalesVnd: string | null
  actualConsumptionCostVnd: string | null
  managementMarginVnd: string | null
  assurance: string
  sourceOrderItemCount: number
  consumptionCount: number
}

type InventoryCostTrend = {
  date: string
  actualConsumptionCostVnd: string | null
  actualConsumptionAssurance: string
  wasteCostVnd: string | null
  wasteCostAssurance: string
}

type InventoryCostReport = {
  valuationMethod: string
  inventoryValueVnd: string | null
  inventoryValueAssurance: string
  actualConsumptionCostVnd: string | null
  actualConsumptionAssurance: string
  wasteCostVnd: string | null
  wasteCostAssurance: string
  recipeStandardCosts: RecipeStandardCost[]
  grossSalesVnd: string | null
  allocatedSuccessfulRefundsVnd: string | null
  netSalesVnd: string | null
  salesAssurance: string
  salesReason: string
  managementMarginVnd: string | null
  managementMarginAssurance: string
  managementMarginReason: string
  managementContributionAfterWasteVnd: string | null
  managementContributionAssurance: string
  productCostVisibility: ProductCostVisibility[]
  costTrend: InventoryCostTrend[]
}

export type {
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
}
