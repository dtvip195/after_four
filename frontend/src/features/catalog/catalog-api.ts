import { ApiRepresentationError, apiRequest } from "@/lib/api-client"
import { array, boolean, envelope, integer, record, resource, string } from "@/lib/contract-decoder"

import type {
  BranchAssortmentRecord,
  BranchCommercialMenu,
  CatalogAdministrationSnapshot,
  CatalogContextBrand,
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
} from "@/features/catalog/types/catalog"

type CatalogRequest = (
  path: string,
  options?: {
    method?: "GET" | "POST" | "PUT" | "PATCH" | "DELETE"
    body?: unknown
    headers?: Record<string, string>
    csrf?: boolean
    signal?: AbortSignal
  }
) => Promise<unknown>

type BranchMenuPage = {
  branchId: string
  items: CommercialMenuItem[]
  nextCursor: string | null
  hasMore: boolean
}

type BranchMenuPageReader = (branchId: string, after: string | null, signal?: AbortSignal) => Promise<BranchMenuPage>

async function readCatalogContexts(): Promise<CatalogContextDirectory> {
  return decodeContextDirectory(await apiRequest("/api/v1/catalog-contexts"))
}

async function readPosCatalogContexts(): Promise<CatalogContextDirectory> {
  return decodeContextDirectory(await apiRequest("/api/v1/pos/catalog-contexts"))
}

function decodeContextDirectory(value: unknown): CatalogContextDirectory {
  const attributes = resource(envelope(value).data).attributes
  return {
    scopeName: string(attributes.brand_name),
    brands: array(attributes.brands).map(decodeContextBrand),
  }
}

function decodeContextBrand(value: unknown): CatalogContextBrand {
  const brand = record(value)
  return {
    id: string(brand.id),
    name: string(brand.name),
    branches: array(brand.branches).map((branchValue) => {
      const branch = record(branchValue)
      return { id: string(branch.id), name: string(branch.name), timezone_name: string(branch.timezone_name) }
    }),
  }
}

async function readCatalogAdministration(brandId: string, branchId: string) {
  return decodeCatalogAdministration(await apiRequest(
    `/api/v1/brands/${brandId}/catalog-administration?branch_id=${branchId}`
  ))
}

async function catalogMutation(
  path: string,
  method: "POST" | "PUT" | "PATCH",
  data?: Record<string, unknown>,
  options: { version?: number; idempotencyKey?: string } = {},
  request: CatalogRequest = apiRequest,
) {
  const headers: Record<string, string> = {}
  if (options.version !== undefined) headers["If-Match"] = `"v${options.version}"`
  if (options.idempotencyKey) headers["Idempotency-Key"] = options.idempotencyKey
  const root = envelope(await request(path, {
    method,
    body: data === undefined ? undefined : { data },
    csrf: true,
    headers,
  }))
  const item = resource(root.data)
  return { data: { type: item.type, id: item.id, attributes: item.attributes }, meta: root.meta }
}

async function collectBranchMenuPages(
  branchId: string,
  readPage: BranchMenuPageReader,
  signal?: AbortSignal,
): Promise<BranchCommercialMenu> {
  const items: CommercialMenuItem[] = []
  const seenCursors = new Set<string>()
  const seenVariantIds = new Set<string>()
  let after: string | null = null
  for (let pageNumber = 0; pageNumber < 100; pageNumber += 1) {
    const page = await readPage(branchId, after, signal)
    if (page.branchId !== branchId) {
      throw new Error("Phạm vi thực đơn chi nhánh đã thay đổi trong khi phân trang")
    }
    for (const item of page.items) {
      if (seenVariantIds.has(item.variant_id)) {
        throw new Error("Phân trang thực đơn chi nhánh trả về biến thể trùng lặp")
      }
      seenVariantIds.add(item.variant_id)
      items.push(item)
    }
    const next = page.nextCursor
    if (!page.hasMore) {
      if (next !== null) {
        throw new Error("Siêu dữ liệu hoàn chỉnh của phân trang thực đơn chi nhánh không nhất quán")
      }
      return { branchId, items }
    }
    if (next === null) {
      throw new Error("Siêu dữ liệu hoàn chỉnh của phân trang thực đơn chi nhánh không nhất quán")
    }
    if (seenCursors.has(next)) throw new Error("Vị trí phân trang thực đơn chi nhánh bị lặp lại")
    seenCursors.add(next)
    after = next
  }

  throw new Error("Phân trang thực đơn chi nhánh vượt quá giới hạn an toàn")
}

async function readBranchMenuPage(
  branchId: string,
  after: string | null,
  signal?: AbortSignal,
  request: CatalogRequest = apiRequest,
): Promise<BranchMenuPage> {
  const query = new URLSearchParams({ "page[limit]": "50" })
  if (after) query.set("page[after]", after)
  const response = envelope(await request(`/api/v1/branches/${branchId}/menu?${query.toString()}`, { signal }))
  const attributes = resource(response.data).attributes
  const page = record(response.meta.page)
  return {
    branchId: string(attributes.branch_id),
    items: array(attributes.items).map(decodeCommercialMenuItem),
    nextCursor: page.next_cursor === null ? null : string(page.next_cursor),
    hasMore: boolean(page.has_more),
  }
}

async function readBranchMenu(
  branchId: string,
  signal?: AbortSignal,
  request: CatalogRequest = apiRequest,
): Promise<BranchCommercialMenu> {
  return collectBranchMenuPages(
    branchId,
    (pageBranchId, after, pageSignal) => readBranchMenuPage(pageBranchId, after, pageSignal, request),
    signal,
  )
}

async function quoteVariant(
  branchId: string,
  variantId: string,
  selections: Record<string, string[]>
) {
  const response = envelope(await apiRequest(
    `/api/v1/branches/${branchId}/catalog-quotes`,
    {
      method: "POST",
      body: { data: { variant_id: variantId, selections } },
      csrf: true,
    }
  ))
  return decodeCommercialMenuItem(resource(response.data).attributes)
}

function decodeCatalogAdministration(value: unknown): CatalogAdministrationSnapshot {
  const attributes = resource(envelope(value).data).attributes
  const bounds = record(attributes.collection_bounds)
  const rawLimits = record(bounds.limits)
  const limits: Record<string, number> = {}
  for (const [key, limit] of Object.entries(rawLimits)) limits[key] = integer(limit)
  const gates = record(attributes.policy_gates)
  const pricePublication = string(gates.price_publication)
  if (pricePublication !== "owner_decision_required") throw new ApiRepresentationError()
  return {
    brand_id: string(attributes.brand_id),
    branch_id: string(attributes.branch_id),
    categories: array(attributes.categories).map(decodeCategory),
    products: array(attributes.products).map(decodeProduct),
    variants: array(attributes.variants).map(decodeVariant),
    modifier_groups: array(attributes.modifier_groups).map(decodeModifierGroup),
    modifier_applications: array(attributes.modifier_applications).map(decodeModifierApplication),
    price_versions: array(attributes.price_versions).map(decodePriceVersion),
    branch_assortment: array(attributes.branch_assortment).map(decodeBranchAssortment),
    branch_menu: attributes.branch_menu === null ? null : decodeBranchMenu(attributes.branch_menu),
    collection_bounds: { limits, truncated: array(bounds.truncated).map(string) },
    policy_gates: {
      price_publication: pricePublication,
      price_publication_decision: string(gates.price_publication_decision),
    },
  }
}

function lifecycleStatus(value: unknown): LifecycleStatus {
  const status = string(value)
  if (status !== "draft" && status !== "active" && status !== "inactive" && status !== "archived") {
    throw new ApiRepresentationError()
  }
  return status
}

function decodeCategory(value: unknown): CategoryRecord {
  const item = record(value)
  return {
    id: string(item.id), brand_id: string(item.brand_id), code: string(item.code), name: string(item.name),
    position: integer(item.position), lifecycle_status: lifecycleStatus(item.lifecycle_status), lock_version: integer(item.lock_version),
  }
}

function decodeProduct(value: unknown): ProductRecord {
  const item = record(value)
  return {
    id: string(item.id), brand_id: string(item.brand_id), category_id: string(item.category_id), code: string(item.code),
    name: string(item.name), description: item.description === null ? null : string(item.description),
    lifecycle_status: lifecycleStatus(item.lifecycle_status), lock_version: integer(item.lock_version),
  }
}

function decodeVariant(value: unknown): VariantRecord {
  const item = record(value)
  return {
    id: string(item.id), brand_id: string(item.brand_id), product_id: string(item.product_id), code: string(item.code),
    name: string(item.name), position: integer(item.position), lifecycle_status: lifecycleStatus(item.lifecycle_status),
    customer_visible: boolean(item.customer_visible), lock_version: integer(item.lock_version),
  }
}

function decodeModifierOption(value: unknown): ModifierOptionRecord {
  const item = record(value)
  return {
    id: string(item.id), brand_id: string(item.brand_id), modifier_group_id: string(item.modifier_group_id),
    code: string(item.code), name: string(item.name), position: integer(item.position),
    lifecycle_status: lifecycleStatus(item.lifecycle_status), lock_version: integer(item.lock_version),
  }
}

function decodeModifierGroup(value: unknown): ModifierGroupRecord {
  const item = record(value)
  return {
    id: string(item.id), brand_id: string(item.brand_id), code: string(item.code), name: string(item.name),
    minimum_selections: integer(item.minimum_selections), maximum_selections: integer(item.maximum_selections),
    position: integer(item.position), lifecycle_status: lifecycleStatus(item.lifecycle_status),
    lock_version: integer(item.lock_version), options: array(item.options).map(decodeModifierOption),
  }
}

function decodeModifierApplication(value: unknown): ModifierApplicationRecord {
  const item = record(value)
  return {
    id: string(item.id), brand_id: string(item.brand_id), modifier_group_id: string(item.modifier_group_id),
    product_id: string(item.product_id), variant_id: item.variant_id === null ? null : string(item.variant_id),
    enabled: boolean(item.enabled), position: integer(item.position), lock_version: integer(item.lock_version),
  }
}

function decodePriceVersion(value: unknown): PriceVersionRecord {
  const item = record(value)
  const currency = string(item.currency_code)
  if (currency !== "VND") throw new ApiRepresentationError()
  const status = priceLifecycleStatus(item.lifecycle_status)
  const provenance = priceProvenanceStatus(item.creation_provenance_status)
  return {
    id: string(item.id), brand_id: string(item.brand_id),
    branch_id: string(item.branch_id), variant_id: string(item.variant_id),
    created_by_actor_id: item.created_by_actor_id === null ? null : string(item.created_by_actor_id),
    creation_request_id: string(item.creation_request_id), creation_provenance_status: provenance,
    amount_minor: string(item.amount_minor), currency_code: currency,
    lifecycle_status: status, effective_from: string(item.effective_from),
    effective_until: item.effective_until === null ? null : string(item.effective_until),
    submitted_at: item.submitted_at === null ? null : string(item.submitted_at),
    published_at: item.published_at === null ? null : string(item.published_at),
    cancelled_at: item.cancelled_at === null ? null : string(item.cancelled_at),
    publication_decision_reference: item.publication_decision_reference === null ? null : string(item.publication_decision_reference),
    lock_version: integer(item.lock_version),
  }
}

function priceProvenanceStatus(value: unknown): PriceVersionRecord["creation_provenance_status"] {
  const status = string(value)
  if (
    status === "historical_creator_unverified" ||
    status === "historical_actor_verified" ||
    status === "future_actor_bound"
  ) return status
  throw new ApiRepresentationError()
}

function priceLifecycleStatus(value: unknown): PriceVersionRecord["lifecycle_status"] {
  const status = string(value)
  if (status === "draft" || status === "submitted" || status === "published" || status === "cancelled") return status
  throw new ApiRepresentationError()
}

function decodeBranchAssortment(value: unknown): BranchAssortmentRecord {
  const item = record(value)
  return {
    id: string(item.id), brand_id: string(item.brand_id),
    branch_id: string(item.branch_id), variant_id: string(item.variant_id), included: boolean(item.included),
    available: boolean(item.available), position: integer(item.position), lock_version: integer(item.lock_version),
  }
}

function decodeBranchMenu(value: unknown): CatalogAdministrationSnapshot["branch_menu"] {
  const item = record(value)
  const status = string(item.publication_status)
  if (status !== "draft" && status !== "published") throw new ApiRepresentationError()
  return {
    id: string(item.id), publication_status: status,
    published_at: item.published_at === null ? null : string(item.published_at),
    publication_revision: integer(item.publication_revision), lock_version: integer(item.lock_version),
  }
}

function decodeCommercialMenuItem(value: unknown): CommercialMenuItem {
  const item = record(value)
  const category = record(item.category)
  const product = record(item.product)
  const priceValue = item.price
  const price = priceValue === null ? null : record(priceValue)
  const currencyCode = price ? string(price.currency_code) : null
  if (currencyCode !== null && currencyCode !== "VND") throw new ApiRepresentationError()
  return {
    branch_id: string(item.branch_id),
    variant_id: string(item.variant_id),
    category: { id: string(category.id), name: string(category.name) },
    product: { id: string(product.id), name: string(product.name) },
    variant_name: string(item.variant_name),
    sellable: boolean(item.sellable),
    accepted: boolean(item.accepted),
    rejection_reasons: array(item.rejection_reasons).map(string),
    price: price ? {
      price_version_id: string(price.price_version_id),
      amount_minor: string(price.amount_minor),
      currency_code: currencyCode as "VND",
      effective_from: string(price.effective_from),
      resolved_at: string(price.resolved_at),
    } : null,
    modifier_groups: array(item.modifier_groups).map((groupValue) => {
      const group = record(groupValue)
      return {
        id: string(group.id), code: string(group.code), name: string(group.name),
        minimum_selections: integer(group.minimum_selections), maximum_selections: integer(group.maximum_selections),
        position: integer(group.position),
        options: array(group.options).map((optionValue) => {
          const option = record(optionValue)
          return { id: string(option.id), code: string(option.code), name: string(option.name), position: integer(option.position) }
        }),
      }
    }),
    selections_valid: boolean(item.selections_valid),
    selection_reasons: array(item.selection_reasons).map(string),
    menu_revision: integer(item.menu_revision),
    evaluated_at: string(item.evaluated_at),
  }
}

export {
  catalogMutation,
  collectBranchMenuPages,
  quoteVariant,
  readBranchMenu,
  readCatalogAdministration,
  readCatalogContexts,
  readPosCatalogContexts,
  decodeCatalogAdministration,
}
export type { BranchMenuPage, BranchMenuPageReader, CatalogRequest }
