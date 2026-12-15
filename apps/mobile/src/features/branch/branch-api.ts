import { apiRequest } from "@/infrastructure/api/api-client"
import { array, integer, optionalString, record, string } from "@/infrastructure/api/contract-decoder"

type Branch = {
  id: string
  membershipId: string
  name: string
  timezoneName: string
  permissionProfileName: string
  permissionProfileVersion: number
  capabilities: string[]
}
type Brand = { id: string; name: string; branches: Branch[] }
type BranchDirectory = { brands: Brand[]; selectedMembershipId: string | null }

function branchHasCapability(branch: Branch | null, capability: string) {
  return branch?.capabilities.includes(capability) ?? false
}

function decodeBranchDirectory(value: unknown): BranchDirectory {
  const payload = record(value)
  const brands = new Map<string, Brand>()
  for (const rawMembership of array(payload.memberships)) {
    const membership = record(rawMembership)
    const brandId = string(membership.brand_id)
    const brand = brands.get(brandId) ?? {
      id: brandId,
      name: string(membership.brand_name),
      branches: [],
    }
    brand.branches.push({
      id: string(membership.branch_id),
      membershipId: string(membership.id),
      name: string(membership.branch_name),
      timezoneName: string(membership.branch_timezone_name),
      permissionProfileName: string(membership.permission_profile_name),
      permissionProfileVersion: integer(membership.permission_profile_version),
      capabilities: array(membership.capability_codes).map(string),
    })
    brands.set(brandId, brand)
  }
  return {
    brands: [...brands.values()],
    selectedMembershipId: optionalString(payload.selected_membership_id),
  }
}

async function readAuthorizedBranches(signal?: AbortSignal) {
  return decodeBranchDirectory(await apiRequest("/api/v1/auth/session/branches", { signal }))
}

async function selectAuthorizedBranch(membershipId: string) {
  await apiRequest("/api/v1/auth/session/branch", {
    method: "PATCH",
    body: { membership_id: membershipId },
  })
}

export { branchHasCapability, decodeBranchDirectory, readAuthorizedBranches, selectAuthorizedBranch }
export type { Branch, BranchDirectory, Brand }
