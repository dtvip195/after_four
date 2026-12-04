import { apiRequest } from "@/lib/api-client"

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
  const response = await apiRequest<ResourceEnvelope<ContextAttributes>>("/api/v1/pos/catalog-contexts")
  return {
    organizationName: response.data.attributes.organization_name,
    brands: response.data.attributes.brands,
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
  const response = await apiRequest<
    ResourceEnvelope<{ branch_id: string; items: CommercialMenuItem[] }> & {
      meta: { page: { next_cursor: string | null; has_more: boolean } }
    }
  >(`/api/v1/branches/${branchId}/menu?${query.toString()}`)
  return {
    branchId: response.data.attributes.branch_id,
    items: response.data.attributes.items,
    nextCursor: response.meta.page.next_cursor,
    hasMore: response.meta.page.has_more,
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
  const response = await apiRequest<ResourceEnvelope<CommercialMenuItem>>(
    `/api/v1/branches/${branchId}/catalog-quotes`,
    {
      method: "POST",
      body: { data: { variant_id: variantId, selections } },
      csrf: true,
    }
  )
  return response.data.attributes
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
