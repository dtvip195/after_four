type AuthSession = {
  userId: string
  brandId: string
  branchId: string | null
  workforceBranchMembershipId: string | null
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
}

export type { AuthSession, BranchMembership, SignInInput }
