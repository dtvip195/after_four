type OwnerDashboardBranch = {
  id: string
  name: string
  timezoneName: string
  status: string
}

type OwnerDashboardData = {
  brand: {
    name: string
    status: string
  }
  branches: {
    total: number
    active: number
    suspended: number
    closed: number
    items: OwnerDashboardBranch[]
  }
  workforce: {
    total: number
    managers: number
    staff: number
    active: number
    inactive: number
  }
  permissions: {
    profiles: number
    publishedProfiles: number
    assignedMemberships: number
    unassignedAccounts: number
  }
}

type OwnerDashboardBranchOption = {
  id: string
  name: string
  timezoneName: string
}

type OwnerDashboardBranchContext = {
  selectedBranchId: string | null
  version: number
  branches: OwnerDashboardBranchOption[]
}

export type {
  OwnerDashboardBranch,
  OwnerDashboardBranchContext,
  OwnerDashboardBranchOption,
  OwnerDashboardData,
}
