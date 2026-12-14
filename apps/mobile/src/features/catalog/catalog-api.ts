import { ApiRepresentationError } from "@/infrastructure/api/errors"
import { apiRequest } from "@/infrastructure/api/api-client"
import { array, boolean, envelope, integer, record, resource, string } from "@/infrastructure/api/contract-decoder"

type CommercialMenuItem = {
  branchId: string
  variantId: string
  category: { id: string; name: string }
  product: { id: string; name: string }
  variantName: string
  sellable: boolean
  accepted: boolean
  rejectionReasons: string[]
  price: null | {
    priceVersionId: string
    amount: string
    currency: "VND"
    effectiveFrom: string
    resolvedAt: string
  }
  modifierGroups: {
    id: string
    code: string
    name: string
    minimumSelections: number
    maximumSelections: number
    position: number
    options: { id: string; code: string; name: string; position: number }[]
  }[]
  selectionsValid: boolean
  selectionReasons: string[]
  menuRevision: number
  evaluatedAt: string
}

type BranchMenu = { branchId: string; items: CommercialMenuItem[] }

function decodeMenuItem(value: unknown): CommercialMenuItem {
  const item = record(value)
  const category = record(item.category)
  const product = record(item.product)
  const rawPrice = item.price
  const price = rawPrice === null ? null : record(rawPrice)
  const currency = price ? string(price.currency_code) : null
  if (currency !== null && currency !== "VND") throw new ApiRepresentationError()
  return {
    branchId: string(item.branch_id),
    variantId: string(item.variant_id),
    category: { id: string(category.id), name: string(category.name) },
    product: { id: string(product.id), name: string(product.name) },
    variantName: string(item.variant_name),
    sellable: boolean(item.sellable),
    accepted: boolean(item.accepted),
    rejectionReasons: array(item.rejection_reasons).map(string),
    price: price ? {
      priceVersionId: string(price.price_version_id),
      amount: string(price.amount_minor),
      currency: "VND",
      effectiveFrom: string(price.effective_from),
      resolvedAt: string(price.resolved_at),
    } : null,
    modifierGroups: array(item.modifier_groups).map((groupValue) => {
      const group = record(groupValue)
      return {
        id: string(group.id),
        code: string(group.code),
        name: string(group.name),
        minimumSelections: integer(group.minimum_selections),
        maximumSelections: integer(group.maximum_selections),
        position: integer(group.position),
        options: array(group.options).map((optionValue) => {
          const option = record(optionValue)
          return {
            id: string(option.id),
            code: string(option.code),
            name: string(option.name),
            position: integer(option.position),
          }
        }),
      }
    }),
    selectionsValid: boolean(item.selections_valid),
    selectionReasons: array(item.selection_reasons).map(string),
    menuRevision: integer(item.menu_revision),
    evaluatedAt: string(item.evaluated_at),
  }
}

async function readMenuPage(branchId: string, after: string | null, signal?: AbortSignal) {
  const query = new URLSearchParams({ "page[limit]": "50" })
  if (after) query.set("page[after]", after)
  const root = envelope(await apiRequest(`/api/v1/branches/${branchId}/menu?${query}`, { signal }))
  const attributes = resource(root.data, "branch_commercial_menu").attributes
  const page = record(root.meta.page)
  return {
    branchId: string(attributes.branch_id),
    items: array(attributes.items).map(decodeMenuItem),
    nextCursor: page.next_cursor === null ? null : string(page.next_cursor),
    hasMore: boolean(page.has_more),
  }
}

async function readBranchMenu(branchId: string, signal?: AbortSignal): Promise<BranchMenu> {
  const items: CommercialMenuItem[] = []
  const variants = new Set<string>()
  const cursors = new Set<string>()
  let after: string | null = null
  for (let pageNumber = 0; pageNumber < 100; pageNumber += 1) {
    const page = await readMenuPage(branchId, after, signal)
    if (page.branchId !== branchId) throw new ApiRepresentationError()
    for (const item of page.items) {
      if (variants.has(item.variantId)) throw new ApiRepresentationError()
      variants.add(item.variantId)
      items.push(item)
    }
    if (!page.hasMore) {
      if (page.nextCursor !== null) throw new ApiRepresentationError()
      return { branchId, items }
    }
    if (!page.nextCursor || cursors.has(page.nextCursor)) throw new ApiRepresentationError()
    cursors.add(page.nextCursor)
    after = page.nextCursor
  }
  throw new ApiRepresentationError()
}

async function quoteVariant(branchId: string, variantId: string, selections: Record<string, string[]>) {
  const root = envelope(await apiRequest(`/api/v1/branches/${branchId}/catalog-quotes`, {
    method: "POST",
    body: { data: { variant_id: variantId, selections } },
  }))
  return decodeMenuItem(resource(root.data).attributes)
}

function normalizeSearch(value: string) {
  return value.normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLocaleLowerCase("vi-VN").trim()
}

function filterMenu(items: CommercialMenuItem[], query: string, categoryId: string | null) {
  const normalized = normalizeSearch(query)
  return items.filter((item) => {
    if (categoryId && item.category.id !== categoryId) return false
    if (!normalized) return true
    return normalizeSearch(`${item.product.name} ${item.variantName}`).includes(normalized)
  })
}

export { decodeMenuItem, filterMenu, normalizeSearch, quoteVariant, readBranchMenu }
export type { BranchMenu, CommercialMenuItem }
