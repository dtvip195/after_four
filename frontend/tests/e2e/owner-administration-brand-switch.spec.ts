import { expect, test } from "@playwright/test"

const ownerId = "00000000-0000-4000-8000-000000000001"
const brandId = "00000000-0000-4000-8000-00000000000a"

test("Owner Platform is bound to the session Brand and exposes no Brand switch", async ({ page }) => {
  let branchReads = 0
  let employeeReads = 0
  await page.route("**/api/v1/**", async (route) => {
    const path = new URL(route.request().url()).pathname
    if (path === "/api/v1/auth/session-availability") return route.fulfill({ json: { kind: "owner" } })
    if (path === "/api/v1/owner/session") {
      await route.fulfill({ json: {
        session: { owner_identity_id: ownerId, brand_id: brandId, selected_branch_id: null },
      } })
      return
    }
    if (path === "/api/v1/owner/dashboard") {
      await route.fulfill({ json: { brand: { name: "After four", status: "active" }, branches: { total: 1, active: 1, suspended: 0, closed: 0, items: [] }, workforce: { total: 0, managers: 0, staff: 0, active: 0, inactive: 0 }, permissions: { profiles: 0, published_profiles: 0, assigned_memberships: 0, unassigned_accounts: 0 } } })
      return
    }
    if (path === "/api/v1/owner/session/branches") {
      await route.fulfill({ json: { data: { type: "owner_branch_context", id: "owner-context", attributes: { selected_branch_id: null, version: 1, role_key: "owner", capability_codes: [], branches: [] } } } })
      return
    }
    if (path === "/api/v1/owner/brand/branches") {
      branchReads += 1
      await route.fulfill({ json: { branches: [
        { id: "branch-a", brand_id: brandId, name: "Hội An", timezone_name: "Asia/Ho_Chi_Minh", status: "active" },
      ] } })
      return
    }
    if (path === "/api/v1/owner/brand/employees") {
      employeeReads += 1
      await route.fulfill({ json: { employees: [
        { id: "employee-a", user_id: "account-a", brand_id: brandId, employee_code: "staff.one", display_name: "Staff One", phone: "0900000000", national_id: null, note: null, employee_type: "staff", status: "active", version: 0, assignments: [] },
      ] } })
      return
    }
    if (path === "/api/v1/owner/settings/permissions/catalogue") return route.fulfill({ json: { capabilities: {}, report_categories: [], period_scopes: [], branch_scopes: [] } })
    if (path === "/api/v1/owner/settings/permissions/profiles") return route.fulfill({ json: { profiles: [] } })
    if (path === "/api/v1/owner/settings/permissions/directory") return route.fulfill({ json: { accounts: [], branches: [], published_revisions: [] } })
    if (path === "/api/v1/owner/settings/permissions/assignments") return route.fulfill({ json: { assignments: [] } })
    if (path === "/api/v1/platform/root/session" || path === "/api/v1/auth/session") {
      await route.fulfill({ status: 401, json: { error: { code: "authentication_required" } } })
      return
    }
    await route.fulfill({ status: 404, json: { error: { code: "not_found" } } })
  })

  await page.goto("/owner/branches")
  await expect(page.getByText("After four", { exact: true }).first()).toBeVisible()
  await expect(page.getByText(brandId, { exact: true })).toHaveCount(0)
  await expect(page.getByText("Hội An", { exact: true })).toBeVisible()
  await page.goto("/owner/employees")
  await expect(page.getByRole("cell", { name: "Staff One", exact: true })).toBeVisible()
  await expect(page.getByLabel("Thương hiệu", { exact: true })).toHaveCount(0)
  expect(branchReads).toBeGreaterThan(0)
  expect(employeeReads).toBeGreaterThan(0)

  for (const viewport of [{ width: 390, height: 844 }, { width: 768, height: 1024 }]) {
    await page.setViewportSize(viewport)
    const dimensions = await page.evaluate(() => ({
      clientWidth: document.documentElement.clientWidth,
      scrollWidth: document.documentElement.scrollWidth,
    }))
    expect(dimensions.scrollWidth, `Owner Platform overflows at ${viewport.width}px`)
      .toBeLessThanOrEqual(dimensions.clientWidth + 1)
  }
})

test("Owner Platform validates Branch and workforce input locally without API traffic", async ({ page }) => {
  let mutationRequests = 0
  await page.route("**/api/v1/**", async (route) => {
    const request = route.request()
    const path = new URL(request.url()).pathname
    if (path === "/api/v1/auth/session-availability") return route.fulfill({ json: { kind: "owner" } })
    if (request.method() !== "GET") mutationRequests += 1
    if (path === "/api/v1/owner/session") {
      await route.fulfill({ json: {
        session: { owner_identity_id: ownerId, brand_id: brandId, selected_branch_id: null },
      } })
      return
    }
    if (path === "/api/v1/owner/dashboard") {
      await route.fulfill({ json: { brand: { name: "After four", status: "active" }, branches: { total: 0, active: 0, suspended: 0, closed: 0, items: [] }, workforce: { total: 0, managers: 0, staff: 0, active: 0, inactive: 0 }, permissions: { profiles: 0, published_profiles: 0, assigned_memberships: 0, unassigned_accounts: 0 } } })
      return
    }
    if (path === "/api/v1/owner/session/branches") {
      await route.fulfill({ json: { data: { type: "owner_branch_context", id: "owner-context", attributes: { selected_branch_id: null, version: 1, role_key: "owner", capability_codes: [], branches: [] } } } })
      return
    }
    if (path === "/api/v1/owner/brand/branches") {
      await route.fulfill({ json: { branches: [] } })
      return
    }
    if (path === "/api/v1/owner/brand/employees") {
      await route.fulfill({ json: { employees: [] } })
      return
    }
    if (path === "/api/v1/owner/settings/permissions/catalogue") return route.fulfill({ json: { capabilities: {}, report_categories: [], period_scopes: [], branch_scopes: [] } })
    if (path === "/api/v1/owner/settings/permissions/profiles") return route.fulfill({ json: { profiles: [] } })
    if (path === "/api/v1/owner/settings/permissions/directory") return route.fulfill({ json: { accounts: [], branches: [], published_revisions: [] } })
    if (path === "/api/v1/owner/settings/permissions/assignments") return route.fulfill({ json: { assignments: [] } })
    await route.fulfill({ status: 401, json: { error: { code: "authentication_required" } } })
  })

  await page.goto("/owner/branches")
  const branchButton = page.getByRole("button", { name: "Tạo chi nhánh" })
  await expect(branchButton).toBeEnabled()
  await branchButton.click()
  await expect(page.getByRole("alert")).toContainText("Thông tin không hợp lệ. Vui lòng kiểm tra lại.")

  await page.goto("/owner/employees")
  const employeeButton = page.getByRole("button", { name: "Nhân viên", exact: true })
  await expect(employeeButton).toBeEnabled()
  await employeeButton.click()
  await page.getByRole("button", { name: "Lưu", exact: true }).click()
  await expect(page.getByRole("alert")).toContainText("Vui lòng nhập mã nhân viên.")
  expect(mutationRequests).toBe(0)
})

test("Owner sees status mutations behind Vietnamese confirmation dialogs", async ({ page }) => {
  const mutationRequests: { path: string; body: Record<string, unknown> }[] = []
  await page.addInitScript(() => sessionStorage.setItem("after-four.owner-csrf-token", "owner-csrf-fixture"))
  await page.route("**/api/v1/**", async (route) => {
    const request = route.request()
    const path = new URL(request.url()).pathname
    if (path === "/api/v1/auth/session-availability") return route.fulfill({ json: { kind: "owner" } })
    if (request.method() === "PATCH") {
      mutationRequests.push({ path, body: request.postDataJSON() as Record<string, unknown> })
      return route.fulfill({ json: { branch: { id: "branch-a", status: "suspended", version: 2 }, account: { id: "account-a", status: "suspended", version: 2 } } })
    }
    if (path === "/api/v1/owner/session") {
      return route.fulfill({ json: { session: { owner_identity_id: ownerId, brand_id: brandId, selected_branch_id: null } } })
    }
    if (path === "/api/v1/owner/session/branches") {
      return route.fulfill({ json: { data: { type: "owner_branch_context", id: "owner-context", attributes: { selected_branch_id: null, version: 1, role_key: "owner", capability_codes: [], branches: [] } } } })
    }
    if (path === "/api/v1/owner/brand/branches") {
      return route.fulfill({ json: { branches: [{ id: "branch-a", brand_id: brandId, name: "Hội An", timezone_name: "Asia/Ho_Chi_Minh", status: "active", version: 1 }] } })
    }
    if (path === "/api/v1/owner/brand/accounts") {
      return route.fulfill({ json: { accounts: [{ id: "account-a", brand_id: brandId, account_id: "staff.one", account_name: "Staff One", classification: "staff", status: "active", version: 1 }] } })
    }
    return route.fulfill({ status: 404, json: { error: { code: "not_found" } } })
  })

  await page.goto("/owner/branches")
  await expect(page.getByText("Hội An", { exact: true })).toBeVisible()
  await page.getByRole("button", { name: "Tạm ngưng", exact: true }).click()
  await expect(page.getByRole("alertdialog")).toContainText("Tạm ngưng chi nhánh")
  await page.getByRole("alertdialog").getByRole("button", { name: "Tạm ngưng", exact: true }).click()
  await expect.poll(() => mutationRequests.length).toBe(1)
  expect(mutationRequests[0]).toEqual({
    path: "/api/v1/owner/brand/branches/branch-a/status",
    body: { status: "suspended" },
  })
})
