import { asRecord } from "@/lib/representation"

import type {
  OwnerDashboardBranch,
  OwnerDashboardBranchContext,
  OwnerDashboardBranchOption,
  OwnerDashboardData,
} from "@/features/owner-admin/types/owner-dashboard"

function readText(value: unknown, fallback = "") {
  return typeof value === "string" ? value : fallback
}

function readCount(value: unknown) {
  return typeof value === "number" && Number.isFinite(value) && value >= 0 ? value : 0
}

function readRows(value: unknown) {
  return Array.isArray(value)
    ? value.filter((item): item is Record<string, unknown> => (
      typeof item === "object" && item !== null && !Array.isArray(item)
    ))
    : []
}

function decodeOwnerDashboard(value: unknown): OwnerDashboardData {
  const payload = asRecord(value)
  const brand = asRecord(payload.brand ?? {})
  const branches = asRecord(payload.branches ?? {})
  const workforce = asRecord(payload.workforce ?? {})
  const permissions = asRecord(payload.permissions ?? {})

  const branchItems: OwnerDashboardBranch[] = readRows(branches.items).map((branch) => ({
    id: readText(branch.id),
    name: readText(branch.name, "Chi nhánh chưa đặt tên"),
    timezoneName: readText(branch.timezone_name),
    status: readText(branch.status, "unknown"),
  }))

  return {
    brand: {
      name: readText(brand.name, "Thương hiệu hiện tại"),
      status: readText(brand.status, "unknown"),
    },
    branches: {
      total: readCount(branches.total),
      active: readCount(branches.active),
      suspended: readCount(branches.suspended),
      closed: readCount(branches.closed),
      items: branchItems,
    },
    workforce: {
      total: readCount(workforce.total),
      managers: readCount(workforce.managers),
      staff: readCount(workforce.staff),
      active: readCount(workforce.active),
      inactive: readCount(workforce.inactive),
    },
    permissions: {
      profiles: readCount(permissions.profiles),
      publishedProfiles: readCount(permissions.published_profiles),
      assignedMemberships: readCount(permissions.assigned_memberships),
      unassignedAccounts: readCount(permissions.unassigned_accounts),
    },
  }
}

function decodeOwnerBranchContext(value: unknown): OwnerDashboardBranchContext {
  const payload = asRecord(value)
  const branches = Array.isArray(payload.branches) ? payload.branches : []
  return {
    selectedBranchId: typeof payload.selectedBranchId === "string" ? payload.selectedBranchId : null,
    version: typeof payload.version === "number" ? payload.version : 0,
    branches: branches
      .filter((item): item is Record<string, unknown> => (
        typeof item === "object" && item !== null && !Array.isArray(item)
      ))
      .map((branch): OwnerDashboardBranchOption => ({
        id: readText(branch.id),
        name: readText(branch.name, "Chi nhánh chưa đặt tên"),
        timezoneName: readText(branch.timezone_name),
      })),
  }
}

function timezoneLabel(timezoneName: string) {
  if (timezoneName === "Asia/Ho_Chi_Minh") return "Giờ Việt Nam"
  return "Múi giờ địa phương"
}

export { decodeOwnerBranchContext, decodeOwnerDashboard, timezoneLabel }
