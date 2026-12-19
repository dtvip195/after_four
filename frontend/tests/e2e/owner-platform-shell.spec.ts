import { expect, test, type Page, type Route } from "@playwright/test"

const ownerId = "00000000-0000-4000-8000-000000000001"
const brandId = "00000000-0000-4000-8000-00000000000a"

const ownerRoutes = [
  { path: "/owner/dashboard", heading: "Tổng quan After four" },
  { path: "/owner/menu", heading: "Thực đơn" },
  { path: "/owner/administration", heading: "Quản trị thương hiệu" },
  { path: "/owner/settings/permissions", heading: "Cài đặt quyền" },
  { path: "/owner/growth", heading: "Tăng trưởng và mức độ hoàn thiện nền tảng" },
  { path: "/owner/notifications", heading: "Thông báo" },
] as const

test("mọi route Owner dùng chung global shell và context thân thiện", async ({ page }) => {
  await mockOwnerPlatform(page)

  for (const route of ownerRoutes) {
    await page.goto(route.path)
    await expect(page.getByRole("heading", { name: route.heading, exact: true })).toBeVisible()
    await expect(page.locator('header').getByText("Nền tảng chủ sở hữu", { exact: true })).toBeVisible()
    await expect(page.locator("header")).toHaveCount(1)
    await expect(page.locator("aside")).toHaveAttribute("aria-label", "Thanh điều hướng chủ sở hữu")
    await expect(page.getByText("AFTER FOUR", { exact: true })).toHaveCount(1)
    await expect(page.locator("aside").getByText("AFTER FOUR", { exact: true })).toHaveCount(0)
    await expect(page.getByRole("button", { name: "Đăng xuất" })).toHaveCount(1)
    await expect(page.getByText(brandId, { exact: true })).toHaveCount(0)
    await expect(page.locator('select[aria-label="Chi nhánh đang xem"]:visible')).toBeVisible()
    await expect(page.getByRole("button", { name: "Quay lại trang trước" })).toHaveCount(0)
    await expect(page.getByRole("button", { name: "Về Dashboard" })).toHaveCount(0)
  }

  const layout = await page.evaluate(() => {
    const header = document.querySelector("header")?.getBoundingClientRect()
    const aside = document.querySelector("aside")?.getBoundingClientRect()
    return {
      viewportWidth: window.innerWidth,
      headerWidth: header?.width ?? 0,
      headerBottom: header?.bottom ?? 0,
      sidebarTop: aside?.top ?? 0,
    }
  })
  expect(layout.headerWidth).toBe(layout.viewportWidth)
  expect(layout.sidebarTop).toBeGreaterThanOrEqual(layout.headerBottom - 1)
})

test("sidebar active state và anchor context hoạt động đúng", async ({ page }) => {
  await mockOwnerPlatform(page)
  await page.goto("/owner/dashboard")

  const sidebar = page.locator("aside")
  await sidebar.getByRole("link", { name: "Quản trị thương hiệu" }).click()
  await expect(page).toHaveURL(/\/owner\/administration$/)
  await expect(sidebar.getByRole("link", { name: "Quản trị thương hiệu" })).toHaveAttribute("aria-current", "page")

  await sidebar.getByRole("link", { name: "Chi nhánh" }).click()
  await expect(page).toHaveURL(/\/owner\/administration#owner-branches$/)
  await expect(page.locator("#owner-branches")).toBeVisible()
  await expect(sidebar.getByRole("link", { name: "Chi nhánh" })).toHaveAttribute("aria-current", "page")
})

test("Owner có thể đăng xuất từ từng route", async ({ page }) => {
  for (const route of ownerRoutes) {
    const routePage = await page.context().newPage()
    await mockOwnerPlatform(routePage)
    await routePage.goto(route.path)
    await routePage.locator("header").getByRole("button", { name: "Đăng xuất" }).click()
    await expect(routePage).toHaveURL(/\/owner\/sign-in$/)
    await routePage.goto(route.path)
    await expect(routePage).toHaveURL(/\/owner\/sign-in$/)
    await routePage.close()
  }
})

test("shell không overflow ở desktop, tablet và mobile", async ({ page }) => {
  await mockOwnerPlatform(page)
  for (const viewport of [{ width: 1440, height: 900 }, { width: 768, height: 1024 }, { width: 390, height: 844 }]) {
    await page.setViewportSize(viewport)
    await page.goto("/owner/notifications")
    await expect(page.getByRole("heading", { name: "Thông báo", exact: true })).toBeVisible()
    if (viewport.width < 1024) {
      await expect(page.getByRole("button", { name: "Mở điều hướng chủ sở hữu" })).toBeVisible()
      await expect(page.locator("aside")).not.toBeVisible()
    } else {
      await expect(page.getByRole("button", { name: "Mở điều hướng chủ sở hữu" })).not.toBeVisible()
      await expect(page.locator("aside")).toBeVisible()
    }
    const dimensions = await page.evaluate(() => ({
      clientWidth: document.documentElement.clientWidth,
      scrollWidth: document.documentElement.scrollWidth,
    }))
    expect(dimensions.scrollWidth, `Owner shell overflows at ${viewport.width}px`).toBeLessThanOrEqual(dimensions.clientWidth + 1)
  }
})

async function mockOwnerPlatform(page: Page) {
  let sessionActive = true
  await page.addInitScript(() => sessionStorage.setItem("after-four.owner-csrf-token", "owner-platform-shell-csrf"))
  await page.route("**/api/v1/**", async (route) => {
    const request = route.request()
    const path = new URL(request.url()).pathname
    if (path === "/api/v1/owner/session" && request.method() === "DELETE") {
      sessionActive = false
      return json(route, undefined, 204)
    }
    if (path === "/api/v1/owner/session") return sessionActive
      ? json(route, { session: { owner_identity_id: ownerId, brand_id: brandId, selected_branch_id: null } })
      : json(route, { error: { code: "authentication_required" } }, 401)
    if (path === "/api/v1/owner/dashboard") return json(route, dashboardPayload())
    if (path === "/api/v1/owner/session/branches") return json(route, branchContextPayload())
    if (path === "/api/v1/owner/brand/branches") return json(route, { branches: [{ id: "branch-one", name: "Hai Bà Trưng", status: "active", timezone_name: "Asia/Ho_Chi_Minh" }] })
    if (path === "/api/v1/owner/brand/accounts") return json(route, { accounts: [{ id: "account-one", account_id: "manager.one", account_name: "Quản lý thử nghiệm", classification: "manager", status: "active" }] })
    if (path === "/api/v1/owner/settings/permissions/catalogue") return json(route, { capabilities: {}, report_categories: ["sales"], period_scopes: ["daily"], branch_scopes: ["current_branch"] })
    if (path === "/api/v1/owner/settings/permissions/profiles") return json(route, { profiles: [] })
    if (path === "/api/v1/owner/settings/permissions/directory") return json(route, { accounts: [], branches: [], published_revisions: [] })
    if (path === "/api/v1/owner/settings/permissions/assignments") return json(route, { assignments: [] })
    if (path === "/api/v1/owner/administration/branch-onboarding") return json(route, { data: { onboarding: [] } })
    if (path === "/api/v1/owner/administration/integrations") return json(route, { data: { integrations: [] } })
    if (path === "/api/v1/owner/administration/growth-overview") return json(route, { data: { branches: [], totals: {} } })
    if (path === "/api/v1/owner/notifications") return json(route, { data: { notifications: [], unread_count: 0 }, meta: { page: 1, per_page: 20, total_count: 0, total_pages: 0 } })
    if (path.includes("/catalog-administration")) return json(route, catalogPayload())
    if (path === "/api/v1/auth/session" || path === "/api/v1/platform/root/session") return json(route, { error: { code: "authentication_required" } }, 401)
    return json(route, { error: { code: "not_found" } }, 404)
  })
}

function dashboardPayload() {
  return {
    brand: { id: brandId, name: "After four", slug: "after-four", status: "active" },
    branches: { total: 1, active: 1, suspended: 0, closed: 0, items: [{ id: "branch-one", name: "Hai Bà Trưng", timezone_name: "Asia/Ho_Chi_Minh", status: "active" }] },
    workforce: { total: 1, managers: 1, staff: 0, active: 1, inactive: 0 },
    permissions: { profiles: 1, published_profiles: 1, assigned_memberships: 1, unassigned_accounts: 0 },
  }
}

function branchContextPayload() {
  return { data: { type: "owner_branch_context", id: "owner-branch-context", attributes: { selected_branch_id: null, version: 1, role_key: "owner", capability_codes: [], branches: [{ id: "branch-one", name: "Hai Bà Trưng", timezone_name: "Asia/Ho_Chi_Minh" }] } } }
}

function catalogPayload() {
  return { data: { type: "catalog_administration", id: brandId, attributes: {
    brand_id: brandId,
    branch_id: "branch-one",
    categories: [],
    products: [],
    variants: [],
    modifier_groups: [],
    modifier_applications: [],
    price_versions: [],
    branch_assortment: [],
    branch_menu: null,
    collection_bounds: { limits: {}, truncated: [] },
    policy_gates: { price_publication: "owner_decision_required", price_publication_decision: "CATALOG_EXACT_PRICE_PUBLICATION_AUTHORITY" },
  } } }
}

async function json(route: Route, body: unknown, status = 200) {
  await route.fulfill({ status, contentType: "application/json", body: body === undefined ? "" : JSON.stringify(body) })
}
