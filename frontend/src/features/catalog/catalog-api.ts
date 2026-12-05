import { ApiRepresentationError, apiRequest } from "@/lib/api-client"
import { array, boolean, envelope, integer, record, resource, string } from "@/features/pos/lib/contract-decoder"

import type {
  BranchCommercialMenu,
  CatalogAdministrationSnapshot,
  CatalogContextDirectory,
  CatalogContextBrand,
  CommercialMenuItem,
} from "@/features/catalog/types/catalog"

type ResourceEnvelope<T> = {
  data: {
    type: string
    id: string
    attributes: T
  }
  meta: Record<string, unknown>
}

type ContextAttributes = {
  organization_name: string
  brands: CatalogContextBrand[]
}

type BranchMenuPage = {
  branchId: string
  items: CommercialMenuItem[]
  nextCursor: string | null
  hasMore: boolean
}

type BranchMenuPageReader = (branchId: string, after: string | null) => Promise<BranchMenuPage>

async function readCatalogContexts(): Promise<CatalogContextDirectory> {
  const response = await apiRequest<ResourceEnvelope<ContextAttributes>>("/api/v1/catalog-contexts")
  return {
    organizationName: response.data.attributes.organization_name,
    brands: response.data.attributes.brands,
  }
}

async function readPosCatalogContexts(): Promise<CatalogContextDirectory> {
  const response = envelope(await apiRequest<unknown>("/api/v1/pos/catalog-contexts"))
  const attributes = resource(response.data).attributes
  return {
    organizationName: string(attributes.organization_name),
    brands: array(attributes.brands).map((value) => {
      const brand = record(value)
      return {
        id: string(brand.id),
        name: string(brand.name),
        branches: array(brand.branches).map((branchValue) => {
          const branch = record(branchValue)
          return { id: string(branch.id), name: string(branch.name), timezone_name: string(branch.timezone_name) }
        }),
      }
    }),
  }
}

async function readCatalogAdministration(brandId: string, branchId: string) {
  const response = await apiRequest<ResourceEnvelope<CatalogAdministrationSnapshot>>(
    `/api/v1/brands/${brandId}/catalog-administration?branch_id=${branchId}`
  )
  return response.data.attributes
}

async function catalogMutation(
  path: string,
  method: "POST" | "PUT" | "PATCH",
  data?: Record<string, unknown>,
  options: { version?: number; idempotencyKey?: string } = {}
) {
  const headers: Record<string, string> = {}
  if (options.version !== undefined) headers["If-Match"] = `"v${options.version}"`
  if (options.idempotencyKey) headers["Idempotency-Key"] = options.idempotencyKey
  return apiRequest<ResourceEnvelope<Record<string, unknown>>>(path, {
    method,
    body: data === undefined ? undefined : { data },
    csrf: true,
    headers,
  })
}

async function collectBranchMenuPages(
  branchId: string,
  readPage: BranchMenuPageReader
): Promise<BranchCommercialMenu> {
  const items: CommercialMenuItem[] = []
  const seenCursors = new Set<string>()
  const seenVariantIds = new Set<string>()
  let after: string | null = null
  for (let pageNumber = 0; pageNumber < 100; pageNumber += 1) {
    const page = await readPage(branchId, after)
    if (page.branchId !== branchId) {
      throw new Error("Branch menu scope changed during pagination")
    }
    for (const item of page.items) {
      if (seenVariantIds.has(item.variant_id)) {
        throw new Error("Branch menu pagination returned a duplicate variant")
      }
      seenVariantIds.add(item.variant_id)
      items.push(item)
    }
    const next = page.nextCursor
    if (!page.hasMore) {
      if (next !== null) {
        throw new Error("Branch menu pagination completeness metadata is inconsistent")
      }
      return { branchId, items }
    }
    if (next === null) {
      throw new Error("Branch menu pagination completeness metadata is inconsistent")
    }
    if (seenCursors.has(next)) throw new Error("Branch menu pagination cursor repeated")
    seenCursors.add(next)
    after = next
  }

  throw new Error("Branch menu pagination exceeded its safety bound")
}

async function readBranchMenuPage(branchId: string, after: string | null): Promise<BranchMenuPage> {
  const query = new URLSearchParams({ "page[limit]": "50" })
  if (after) query.set("page[after]", after)
  const response = envelope(await apiRequest<unknown>(`/api/v1/branches/${branchId}/menu?${query.toString()}`))
  const attributes = resource(response.data).attributes
  const page = record(response.meta.page)
  return {
    branchId: string(attributes.branch_id),
    items: array(attributes.items).map(decodeCommercialMenuItem),
    nextCursor: page.next_cursor === null ? null : string(page.next_cursor),
    hasMore: boolean(page.has_more),
  }
}

async function readBranchMenu(branchId: string): Promise<BranchCommercialMenu> {
  return collectBranchMenuPages(branchId, readBranchMenuPage)
}

async function quoteVariant(
  branchId: string,
  variantId: string,
  selections: Record<string, string[]>
) {
  const response = envelope(await apiRequest<unknown>(
    `/api/v1/branches/${branchId}/catalog-quotes`,
    {
      method: "POST",
      body: { data: { variant_id: variantId, selections } },
      csrf: true,
    }
  ))
  return decodeCommercialMenuItem(resource(response.data).attributes)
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
}
export type { BranchMenuPage, BranchMenuPageReader }
