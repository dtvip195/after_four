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

async function readCatalogContexts(): Promise<CatalogContextDirectory> {
  const response = await apiRequest<ResourceEnvelope<ContextAttributes>>("/api/v1/catalog-contexts")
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
  if (options.version !== undefined) headers["If-Match"] = String(options.version)
  if (options.idempotencyKey) headers["Idempotency-Key"] = options.idempotencyKey
  return apiRequest<ResourceEnvelope<Record<string, unknown>>>(path, {
    method,
    body: data === undefined ? undefined : { data },
    csrf: true,
    headers,
  })
}

async function readBranchMenu(branchId: string): Promise<BranchCommercialMenu> {
  const response = await apiRequest<
    ResourceEnvelope<{ branch_id: string; items: CommercialMenuItem[] }>
  >(`/api/v1/branches/${branchId}/menu?page[limit]=50`)
  return {
    branchId: response.data.attributes.branch_id,
    items: response.data.attributes.items,
  }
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
  quoteVariant,
  readBranchMenu,
  readCatalogAdministration,
  readCatalogContexts,
}
