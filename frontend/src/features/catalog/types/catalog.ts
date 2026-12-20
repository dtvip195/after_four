type CatalogContextBranch = {
  id: string
  name: string
  timezone_name: string
}

type CatalogContextBrand = {
  id: string
  name: string
  branches: CatalogContextBranch[]
}

type CatalogContextDirectory = {
  scopeName: string
  brands: CatalogContextBrand[]
}

type LifecycleStatus = "draft" | "active" | "inactive" | "archived"

type CategoryRecord = {
  id: string
  brand_id: string
  code: string
  name: string
  position: number
  lifecycle_status: LifecycleStatus
  lock_version: number
}

type ProductRecord = {
  id: string
  brand_id: string
  category_id: string
  code: string
  name: string
  description: string | null
  lifecycle_status: LifecycleStatus
  lock_version: number
}

type VariantRecord = {
  id: string
  brand_id: string
  product_id: string
  code: string
  name: string
  position: number
  lifecycle_status: LifecycleStatus
  customer_visible: boolean
  lock_version: number
}

type ModifierOptionRecord = {
  id: string
  brand_id: string
  modifier_group_id: string
  code: string
  name: string
  position: number
  lifecycle_status: LifecycleStatus
  lock_version: number
}

type ModifierGroupRecord = {
  id: string
  brand_id: string
  code: string
  name: string
  minimum_selections: number
  maximum_selections: number
  position: number
  lifecycle_status: LifecycleStatus
  lock_version: number
  options: ModifierOptionRecord[]
}

type ModifierApplicationRecord = {
  id: string
  brand_id: string
  modifier_group_id: string
  product_id: string
  variant_id: string | null
  enabled: boolean
  position: number
  lock_version: number
}

type PriceVersionRecord = {
  id: string
  brand_id: string
  branch_id: string
  variant_id: string
  created_by_actor_id: string | null
  creation_request_id: string
  creation_provenance_status:
    | "historical_creator_unverified"
    | "historical_actor_verified"
    | "future_actor_bound"
  amount_minor: string
  currency_code: "VND"
  lifecycle_status: "draft" | "submitted" | "published" | "cancelled"
  effective_from: string
  effective_until: string | null
  submitted_at: string | null
  published_at: string | null
  cancelled_at: string | null
  publication_decision_reference: string | null
  lock_version: number
}

type BranchAssortmentRecord = {
  id: string
  brand_id: string
  branch_id: string
  variant_id: string
  included: boolean
  available: boolean
  position: number
  lock_version: number
}

type BranchMenuRecord = {
  id: string
  publication_status: "draft" | "published"
  published_at: string | null
  publication_revision: number
  lock_version: number
}

type CatalogAdministrationSnapshot = {
  brand_id: string
  branch_id: string
  categories: CategoryRecord[]
  products: ProductRecord[]
  variants: VariantRecord[]
  modifier_groups: ModifierGroupRecord[]
  modifier_applications: ModifierApplicationRecord[]
  price_versions: PriceVersionRecord[]
  branch_assortment: BranchAssortmentRecord[]
  branch_menu: BranchMenuRecord | null
  collection_bounds: {
    limits: Record<string, number>
    truncated: string[]
  }
  policy_gates: {
    price_publication: "owner_decision_required"
    price_publication_decision: string
  }
}

type CatalogProductDraftInput = {
  productId?: string
  productVersion?: number
  categoryId: string
  productCode: string
  productName: string
  description: string
  variantId?: string
  variantVersion?: number
  variantCode: string
  variantName: string
  amountMinor: string
  priceVersionId?: string
  priceVersion?: number
  assortmentVersion?: number
  assortmentDirty?: boolean
  included: boolean
  available: boolean
  modifierGroupIds: string[]
}

type CommercialPrice = {
  price_version_id: string
  amount_minor: string
  currency_code: "VND"
  effective_from: string
  resolved_at: string
}

type CommercialMenuItem = {
  branch_id: string
  variant_id: string
  category: { id: string; name: string }
  product: { id: string; name: string }
  variant_name: string
  sellable: boolean
  accepted: boolean
  rejection_reasons: string[]
  price: CommercialPrice | null
  modifier_groups: Array<{
    id: string
    code: string
    name: string
    minimum_selections: number
    maximum_selections: number
    position: number
    options: Array<{ id: string; code: string; name: string; position: number }>
  }>
  selections_valid: boolean
  selection_reasons: string[]
  menu_revision: number
  evaluated_at: string
}

type BranchCommercialMenu = {
  branchId: string
  items: CommercialMenuItem[]
}

export type {
  BranchAssortmentRecord,
  BranchCommercialMenu,
  CatalogAdministrationSnapshot,
  CatalogProductDraftInput,
  CatalogContextBrand,
  CatalogContextBranch,
  CatalogContextDirectory,
  CategoryRecord,
  CommercialMenuItem,
  LifecycleStatus,
  ModifierApplicationRecord,
  ModifierGroupRecord,
  ModifierOptionRecord,
  PriceVersionRecord,
  ProductRecord,
  VariantRecord,
}
