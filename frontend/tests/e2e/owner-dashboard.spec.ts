import { expect, test, type Page, type Route } from "@playwright/test"

const ownerId = "00000000-0000-4000-8000-000000000001"
const brandId = "00000000-0000-4000-8000-00000000000a"

test("Owner đăng nhập và thấy Dashboard thương hiệu bằng tiếng Việt", async ({ page }) => {
  let sessionActive = false
  await mockOwnerApi(page, {
    sessionActive: () => sessionActive,
    onSignIn: () => { sessionActive = true },
  })

  await page.goto("/owner/sign-in")
  await page.getByLabel("Mã thương hiệu").fill("after-four")
  await page.getByLabel("Mã chủ sở hữu").fill("owner.one")
  await page.getByLabel("Mật khẩu").fill("owner correct horse battery staple")
  await page.getByRole("button", { name: "Đăng nhập" }).click()

  await expect(page).toHaveURL(/\/owner\/dashboard$/)
  await expect(page.getByRole("heading", { name: "Tổng quan After four" })).toBeVisible()
  await expect(page.getByText("2 đang hoạt động", { exact: true })).toBeVisible()
  await expect(page.getByText(brandId, { exact: true })).toHaveCount(0)
  await expect(page.getByText("owner.correct", { exact: false })).toHaveCount(0)
})

test("Dashboard có navigation, làm mới và không overflow ở desktop/tablet/mobile", async ({ page }) => {
  let dashboardReads = 0
  await mockAuthenticatedOwner(page, () => { dashboardReads += 1 })

  for (const viewport of [{ width: 390, height: 844 }, { width: 768, height: 1024 }, { width: 1280, height: 800 }, { width: 1440, height: 900 }]) {
    await page.setViewportSize(viewport)
    await page.goto("/owner/dashboard")
    await expect(page.getByRole("heading", { name: "Tổng quan After four" })).toBeVisible()
    if (viewport.width >= 1024) {
      await expect(page.getByRole("link", { name: /^Chi nhánh$/ }).last()).toHaveAttribute("href", "/owner/branches")
    } else {
      await page.getByRole("button", { name: "Mở điều hướng chủ sở hữu" }).click()
      await expect(page.getByRole("dialog").getByRole("link", { name: "Chi nhánh" })).toHaveAttribute("href", "/owner/branches")
      await page.keyboard.press("Escape")
    }
    if (viewport.width >= 1024) {
      await page.getByRole("button", { name: "Mở các khu vực khác" }).click()
      await expect(page.getByRole("menuitem", { name: "Quyền truy cập" })).toHaveAttribute("href", "/owner/settings/permissions")
      await expect(page.getByRole("menuitem", { name: "Tăng trưởng" })).toHaveAttribute("href", "/owner/growth")
      await page.keyboard.press("Escape")
    } else {
      await page.getByRole("button", { name: "Mở điều hướng chủ sở hữu" }).click()
      await expect(page.getByRole("dialog").getByRole("link", { name: "Quyền truy cập" })).toHaveAttribute("href", "/owner/settings/permissions")
      await page.keyboard.press("Escape")
    }
    await expect(page.locator('select[aria-label="Chi nhánh đang xem"]:visible')).toBeVisible()
    if (viewport.width < 1024) {
      await page.getByRole("button", { name: "Mở điều hướng chủ sở hữu" }).click()
      await expect(page.getByRole("dialog").getByRole("link", { name: "Chi nhánh" })).toBeVisible()
      await page.keyboard.press("Escape")
    }
    const dimensions = await page.evaluate(() => ({
      clientWidth: document.documentElement.clientWidth,
      scrollWidth: document.documentElement.scrollWidth,
    }))
    expect(dimensions.scrollWidth, `Dashboard overflows at ${viewport.width}px`).toBeLessThanOrEqual(dimensions.clientWidth + 1)
  }

  const beforeRefresh = dashboardReads
  await page.getByRole("button", { name: "Làm mới ngữ cảnh chủ sở hữu" }).click()
  await expect.poll(() => dashboardReads).toBe(beforeRefresh + 1)
})

test("Owner có thể chọn Branch trong phạm vi đã được server trả về", async ({ page }) => {
  let selectedBranchId: string | null = null
  await mockAuthenticatedOwner(page, undefined, {
    onSelectBranch: (branchId) => { selectedBranchId = branchId },
  })

  await page.goto("/owner/dashboard")
  const branchSelector = page.locator('select[aria-label="Chi nhánh đang xem"]:visible')
  await expect(branchSelector).toHaveValue("")
  await branchSelector.selectOption("branch-one")
  await expect.poll(() => selectedBranchId).toBe("branch-one")
  await expect(page.getByText("Đã cập nhật chi nhánh đang xem.", { exact: true })).toBeVisible()
  await expect(branchSelector).toHaveValue("branch-one")
})

test("Dashboard giữ layout loading và hiển thị empty state khi chưa có dữ liệu", async ({ page }) => {
  let releaseDashboard: (() => void) | undefined
  const dashboardGate = new Promise<void>((resolve) => { releaseDashboard = resolve })
  await mockAuthenticatedOwner(page, undefined, { dashboardGate })

  await page.goto("/owner/dashboard")
  await expect(page.getByRole("status", { name: "Đang tải tổng quan thương hiệu" })).toBeVisible()
  releaseDashboard?.()
  await expect(page.getByRole("heading", { name: "Tổng quan After four" })).toBeVisible()

  await page.unrouteAll({ behavior: "ignoreErrors" })
  await mockAuthenticatedOwner(page, undefined, { dashboard: emptyDashboardPayload() })
  await page.goto("/owner/dashboard")
  await expect(page.getByRole("region", { name: "Theo dõi thương hiệu" }).getByText("Chưa có chi nhánh", { exact: true })).toBeVisible()
  await expect(page.getByText("Chưa có dữ liệu biểu đồ", { exact: true })).toBeVisible()
})

test("Dashboard hiển thị lỗi tiếng Việt và cho phép thử lại; Owner chưa đăng nhập bị chặn", async ({ page }) => {
  let dashboardReads = 0
  await mockAuthenticatedOwner(page, undefined, {
    onDashboard: () => { dashboardReads += 1 },
    dashboardErrorOnce: true,
  })

  await page.goto("/owner/dashboard")
  await expect(page.getByText("Không thể tải tổng quan", { exact: true })).toBeVisible()
  await expect(page.getByText("Không thể tải tổng quan quản lý thương hiệu. Vui lòng thử lại.", { exact: true })).toBeVisible()
  await page.getByRole("button", { name: "Thử lại" }).click()
  await expect(page.getByRole("heading", { name: "Tổng quan After four" })).toBeVisible()
  // The shared Owner shell resolves Brand context independently from the dashboard data request.
  expect(dashboardReads).toBe(3)

  const isolatedPage = await page.context().newPage()
  await isolatedPage.route("**/api/v1/**", async (route) => json(route, { error: { code: "authentication_required" } }, 401))
  await isolatedPage.goto("/owner/dashboard")
  await expect(isolatedPage).toHaveURL(/\/owner\/sign-in$/)
  await expect(isolatedPage.getByRole("heading", { name: /Tổng quan thương hiệu/ })).toHaveCount(0)
  await isolatedPage.close()
})

type MockOptions = {
  dashboard?: unknown
  dashboardErrorOnce?: boolean
  dashboardGate?: Promise<void>
  onDashboard?: () => void
  onSelectBranch?: (branchId: string) => void
}

async function mockAuthenticatedOwner(page: Page, onDashboard?: () => void, options: MockOptions = {}) {
  await page.addInitScript(() => sessionStorage.setItem("after-four.owner-csrf-token", "owner-dashboard-csrf"))
  await mockOwnerApi(page, { sessionActive: () => true, onDashboard: onDashboard ?? options.onDashboard, options })
}

async function mockOwnerApi(page: Page, input: {
  sessionActive: () => boolean
  onSignIn?: () => void
  onDashboard?: () => void
  options?: MockOptions
}) {
  let failedOnce = false
  await page.route("**/api/v1/**", async (route) => {
    const request = route.request()
    const path = new URL(request.url()).pathname
    if (path === "/api/v1/auth/session-availability") return input.sessionActive() ? json(route, { kind: "owner" }) : route.fulfill({ status: 204 })
    if (path === "/api/v1/owner/session") {
      return json(route, input.sessionActive()
        ? { session: { owner_identity_id: ownerId, brand_id: brandId, selected_branch_id: null } }
        : { error: { code: "authentication_required" } }, input.sessionActive() ? 200 : 401)
    }
    if (path === "/api/v1/owner/authentication/verification") {
      input.onSignIn?.()
      return json(route, { session: { owner_identity_id: ownerId, brand_id: brandId, selected_branch_id: null, csrf_token: "owner-dashboard-csrf" } }, 201)
    }
    if (path === "/api/v1/owner/dashboard") {
      input.onDashboard?.()
      if (input.options?.dashboardGate) await input.options.dashboardGate
      if (input.options?.dashboardErrorOnce && !failedOnce) {
        failedOnce = true
        return json(route, { error: { code: "dashboard_unavailable" } }, 503)
      }
      return json(route, input.options?.dashboard ?? dashboardPayload())
    }
    if (path === "/api/v1/owner/session/branches") return json(route, branchContextPayload())
    if (path === "/api/v1/owner/session/branch" && request.method() === "PATCH") {
      const body = request.postDataJSON() as { branch_id?: string }
      input.options?.onSelectBranch?.(body.branch_id ?? "")
      return json(route, branchContextPayload(body.branch_id ?? null, 2))
    }
    if (path === "/api/v1/auth/session" || path === "/api/v1/platform/root/session") return json(route, { error: { code: "authentication_required" } }, 401)
    return json(route, { error: { code: "not_found" } }, 404)
  })
}

function dashboardPayload() {
  return {
    brand: { id: brandId, name: "After four", slug: "after-four", status: "active" },
    branches: {
      total: 3,
      active: 2,
      suspended: 1,
      closed: 0,
      items: [
        { id: "branch-one", name: "Hai Bà Trưng", timezone_name: "Asia/Ho_Chi_Minh", status: "active" },
        { id: "branch-two", name: "Cửa Đại", timezone_name: "Asia/Ho_Chi_Minh", status: "suspended" },
      ],
    },
    workforce: { total: 8, managers: 2, staff: 6, active: 7, inactive: 1 },
    permissions: { profiles: 3, published_profiles: 2, assigned_memberships: 7, unassigned_accounts: 1 },
  }
}

function emptyDashboardPayload() {
  return {
    brand: { id: brandId, name: "After four", slug: "after-four", status: "active" },
    branches: { total: 0, active: 0, suspended: 0, closed: 0, items: [] },
    workforce: { total: 0, managers: 0, staff: 0, active: 0, inactive: 0 },
    permissions: { profiles: 0, published_profiles: 0, assigned_memberships: 0, unassigned_accounts: 0 },
  }
}

function branchContextPayload(selectedBranchId: string | null = null, version = 1) {
  return {
    data: {
      type: "owner_branch_context",
          id: "owner-branch-context",
          attributes: {
        selected_branch_id: selectedBranchId,
        version,
        role_key: "owner",
        capability_codes: [],
        branches: [
          { id: "branch-one", name: "Hai Bà Trưng", timezone_name: "Asia/Ho_Chi_Minh" },
          { id: "branch-two", name: "Cửa Đại", timezone_name: "Asia/Ho_Chi_Minh" },
        ],
      },
    },
  }
}

async function json(route: Route, body: unknown, status = 200) {
  await route.fulfill({ status, contentType: "application/json", body: JSON.stringify(body) })
}
