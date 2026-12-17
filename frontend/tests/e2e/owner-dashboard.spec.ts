import { expect, test, type Page, type Route } from "@playwright/test"

const ownerId = "00000000-0000-4000-8000-000000000001"
const brandId = "00000000-0000-4000-8000-00000000000a"

test("Owner sign-in lands on the centralized Brand dashboard", async ({ page }) => {
  let sessionActive = false
  await page.route("**/api/v1/**", async (route) => {
    const path = new URL(route.request().url()).pathname
    if (path === "/api/v1/owner/session") {
      return json(route, sessionActive ? {
        session: { owner_identity_id: ownerId, brand_id: brandId, selected_branch_id: null },
      } :
        { error: { code: "authentication_required" } }, sessionActive ? 200 : 401)
    }
    if (path === "/api/v1/owner/authentication/verification") {
      sessionActive = true
      return json(route, { session: {
        owner_identity_id: ownerId,
        brand_id: brandId,
        csrf_token: "owner-dashboard-csrf",
      } }, 201)
    }
    if (path === "/api/v1/owner/dashboard") return json(route, dashboardPayload())
    if (path === "/api/v1/auth/session" || path === "/api/v1/platform/root/session") {
      return json(route, { error: { code: "authentication_required" } }, 401)
    }
    return json(route, { error: { code: "not_found" } }, 404)
  })

  await page.goto("/owner/sign-in")
  await page.getByLabel("Mã thương hiệu").fill("after-four")
  await page.getByLabel("Mã chủ sở hữu").fill("owner.one")
  await page.getByLabel("Mật khẩu").fill("owner correct horse battery staple")
  await page.getByRole("button", { name: "Đăng nhập" }).click()

  await expect(page).toHaveURL(/\/owner\/dashboard$/)
  await expect(page.getByRole("heading", { name: "After four" })).toBeVisible()
  await expect(page.getByText("2 đang hoạt động", { exact: true })).toBeVisible()
  await expect(page.getByText("Platform Root", { exact: false })).toHaveCount(0)
})

test("Owner dashboard links real management areas, refreshes once, and stays responsive", async ({ page }) => {
  let dashboardReads = 0
  await mockAuthenticatedOwner(page, () => { dashboardReads += 1 })

  for (const viewport of [{ width: 390, height: 844 }, { width: 768, height: 1024 }, { width: 1440, height: 900 }]) {
    await page.setViewportSize(viewport)
    await page.goto("/owner/dashboard")
    await expect(page.getByRole("heading", { name: "After four" })).toBeVisible()
    await expect(page.getByRole("link", { name: /Mở trang quản trị/ })).toHaveAttribute("href", "/owner/administration")
    await expect(page.getByRole("link", { name: /Mở cài đặt quyền/ })).toHaveAttribute("href", "/owner/settings/permissions")
    await expect(page.getByRole("link", { name: /Mở trang tăng trưởng/ })).toHaveAttribute("href", "/owner/growth")
    const dimensions = await page.evaluate(() => ({
      clientWidth: document.documentElement.clientWidth,
      scrollWidth: document.documentElement.scrollWidth,
    }))
    expect(dimensions.scrollWidth).toBeLessThanOrEqual(dimensions.clientWidth + 1)
  }

  const beforeRefresh = dashboardReads
  await page.getByRole("button", { name: "Làm mới" }).click()
  await expect.poll(() => dashboardReads).toBe(beforeRefresh + 1)
})

async function mockAuthenticatedOwner(page: Page, onDashboard: () => void) {
  await page.addInitScript(() => sessionStorage.setItem("after-four.owner-csrf-token", "owner-dashboard-csrf"))
  await page.route("**/api/v1/**", async (route) => {
    const path = new URL(route.request().url()).pathname
    if (path === "/api/v1/owner/session") return json(route, {
      session: { owner_identity_id: ownerId, brand_id: brandId, selected_branch_id: null },
    })
    if (path === "/api/v1/owner/dashboard") {
      onDashboard()
      return json(route, dashboardPayload())
    }
    if (path === "/api/v1/auth/session" || path === "/api/v1/platform/root/session") {
      return json(route, { error: { code: "authentication_required" } }, 401)
    }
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

async function json(route: Route, body: unknown, status = 200) {
  await route.fulfill({ status, contentType: "application/json", body: JSON.stringify(body) })
}
