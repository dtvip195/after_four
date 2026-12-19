import { decodeCatalogAdministration, readBranchMenu } from "@/features/catalog/catalog-api"
import { ownerRequest } from "@/features/owner-admin/owner-api"

import type { BranchCommercialMenu, CatalogAdministrationSnapshot } from "@/features/catalog/types/catalog"

async function readOwnerCatalogAdministration(brandId: string, branchId: string): Promise<CatalogAdministrationSnapshot> {
  const query = new URLSearchParams({ branch_id: branchId })
  return decodeCatalogAdministration(await ownerRequest(
    `/api/v1/brands/${brandId}/catalog-administration?${query.toString()}`,
  ))
}

async function readOwnerBranchMenu(branchId: string, signal?: AbortSignal): Promise<BranchCommercialMenu> {
  return readBranchMenu(branchId, signal, ownerRequest)
}

export { readOwnerBranchMenu, readOwnerCatalogAdministration }
