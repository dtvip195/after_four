import { apiRequest } from "@/infrastructure/api/api-client"
import { array, envelope, record, resource, string } from "@/infrastructure/api/contract-decoder"

type Branch = { id: string; name: string; timezoneName: string; capabilities: string[] }
type Brand = { id: string; name: string; branches: Branch[] }
type BranchDirectory = { organizationName: string; brands: Brand[] }

function branchHasCapability(branch: Branch | null, capability: string) {
  return branch?.capabilities.includes(capability) ?? false
}

function decodeBranchDirectory(value: unknown): BranchDirectory {
  const attributes = resource(envelope(value).data, "pos_catalog_context_directory").attributes
  return {
    organizationName: string(attributes.organization_name),
    brands: array(attributes.brands).map((brandValue) => {
      const brand = record(brandValue)
      return {
        id: string(brand.id),
        name: string(brand.name),
        branches: array(brand.branches).map((branchValue) => {
          const branch = record(branchValue)
          return {
            id: string(branch.id),
            name: string(branch.name),
            timezoneName: string(branch.timezone_name),
            capabilities: array(branch.capabilities).map(string),
          }
        }),
      }
    }),
  }
}

async function readAuthorizedBranches(signal?: AbortSignal) {
  return decodeBranchDirectory(await apiRequest("/api/v1/pos/catalog-contexts", { signal }))
}

export { branchHasCapability, decodeBranchDirectory, readAuthorizedBranches }
export type { Branch, BranchDirectory, Brand }
