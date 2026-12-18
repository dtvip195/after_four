type AuthSession = {
  userId: string
  brandId: string
  branchId: string | null
  workforceBranchMembershipId: string | null
  roleKey: string | null
  effectiveCapabilities: string[]
}

type SignInInput = {
  brandId: string
  username: string
  password: string
}

type BranchMembership = {
  id: string
  brandId: string
  brandName: string
  branchId: string
  branchName: string
  branchTimezoneName: string
  permissionProfileName: string
  permissionProfileVersion: number
  roleKey: string | null
  effectiveCapabilities: string[]
}

export type { AuthSession, BranchMembership, SignInInput }
