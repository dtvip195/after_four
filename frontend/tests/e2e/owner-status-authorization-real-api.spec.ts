import { expect, test, type Locator, type Page } from "@playwright/test"

import { seedCatalogFixture, signInAs, type CatalogFixture } from "./catalog-test-support"

const ownerId = "catalog-e2e-permission-owner"

async function signInOwner(page: Page, fixture: CatalogFixture) {
  await page.goto("/owner/sign-in")
  await page.getByLabel("Mã thương hiệu").fill(fixture.brand_id)
  await page.getByLabel("Mã chủ sở hữu").fill(ownerId)
  await page.getByLabel("Mật khẩu").fill(fixture.password)
  await page.getByRole("button", { name: "Đăng nhập", exact: true }).click()
  await expect(page).toHaveURL(/\/owner\/dashboard$/, { timeout: 15_000 })
}

async function directOwnerMutationStatus(page: Page, path: string) {
  return page.evaluate(async (requestPath) => {
    const response = await fetch(requestPath, {
      method: "PATCH",
      credentials: "include",
      headers: { Accept: "application/json", "Content-Type": "application/json" },
      body: JSON.stringify({ status: "suspended" }),
    })
    const payload = await response.json().catch(() => ({})) as { error?: { code?: string } }
    return { status: response.status, code: payload.error?.code ?? null }
  }, path)
}

async function confirm(page: Page, row: Locator, action: string) {
  await row.getByRole("button", { name: action, exact: true }).click()
  await page.getByRole("alertdialog").getByRole("button", { name: action, exact: true }).click()
}

test("Owner changes Branch and Manager/Staff status; Manager and Staff are read-only and denied by API", async ({ page }) => {
  const fixture = seedCatalogFixture()
  const consoleErrors: string[] = []
  const pageErrors: string[] = []
  page.on("console", (message) => {
    if (message.type() === "error" && !message.text().includes("401 (Unauthorized)")) consoleErrors.push(message.text())
  })
  page.on("pageerror", (error) => pageErrors.push(error.message))

  await signInOwner(page, fixture)
  await page.goto("/owner/branches")
  const ownerMain = page.locator("#owner-platform-main")
  await expect(ownerMain.getByText("Playwright Branch", { exact: true })).toBeVisible()

  const branchRow = ownerMain.getByText("Playwright Branch", { exact: true }).locator("xpath=ancestor::div[contains(@class, 'rounded-xl')][1]")
  await confirm(page, branchRow, "Tạm ngưng")
  await expect(branchRow).toContainText("Tạm ngưng")
  await confirm(page, branchRow, "Kích hoạt")
  await expect(branchRow).toContainText("Đang hoạt động")

  for (const [username, accountId] of [
    [fixture.username, "catalog-e2e-manager"],
    [fixture.staff_username, "catalog-e2e-staff"],
  ] as const) {
    await page.context().clearCookies()
    await page.evaluate(() => { localStorage.clear(); sessionStorage.clear() })
    await signInAs(page, fixture, username)
    await page.goto("/owner/branches")
    await expect(page).toHaveURL(/\/owner\/sign-in$/)

    const branchDenied = await directOwnerMutationStatus(
      page,
      `/api/v1/owner/brand/branches/${fixture.branch_id}/status`,
    )
    const accountDenied = await directOwnerMutationStatus(
      page,
      `/api/v1/owner/brand/accounts/${accountId}/status`,
    )
    const employeeDenied = await page.evaluate(async () => {
      const response = await fetch("/api/v1/owner/brand/employees/catalog-e2e-manager", {
        method: "PATCH",
        credentials: "include",
        headers: { Accept: "application/json", "Content-Type": "application/json", "If-Match": '"v0"' },
        body: JSON.stringify({ employee_code: "catalog-e2e-manager", display_name: "Denied", employee_type: "manager", status: "suspended", assignments: [] }),
      })
      const payload = await response.json().catch(() => ({})) as { error?: { code?: string } }
      return { status: response.status, code: payload.error?.code ?? null }
    })
    expect(branchDenied).toEqual({ status: 401, code: "authentication_required" })
    expect(accountDenied).toEqual({ status: 401, code: "authentication_required" })
    expect(employeeDenied).toEqual({ status: 401, code: "authentication_required" })
  }

  await signInOwner(page, fixture)
  await page.goto("/owner/employees")
  await expect(ownerMain.getByRole("cell", { name: "catalog-e2e-manager", exact: true })).toBeVisible()

  const managerRow = ownerMain.locator("tr").filter({ hasText: "catalog-e2e-manager" }).first()
  await managerRow.click()
  await expect(ownerMain.getByText("Hồ sơ nhân viên", { exact: true })).toBeVisible()
  await expect(managerRow.locator("td")).toHaveCount(5)
  await expect(ownerMain.getByText("Mã tài khoản", { exact: true })).toHaveCount(0)
  await expect(ownerMain.getByText("—", { exact: true })).toHaveCount(0)
  await ownerMain.locator("#employee-detail").getByRole("button", { name: "Cập nhật", exact: true }).click()
  const employeeDialog = page.getByRole("dialog")
  const dialogBox = await employeeDialog.boundingBox()
  expect(dialogBox?.width ?? 0).toBeGreaterThan(900)
  await page.getByLabel("Ngày sinh").fill("1992-04-15")
  await page.getByLabel("Giới tính").selectOption("female")
  await page.getByLabel("Số CCCD/Căn cước công dân").fill("012345678901")
  await page.getByLabel("Địa chỉ").fill("12 Nguyễn Huệ")
  await page.getByLabel("Tỉnh/Thành phố").fill("Thành phố Hồ Chí Minh")
  await page.getByLabel("Quận/Huyện").fill("Quận 1")
  await page.getByLabel("Phường/Xã/Đặc khu").fill("Phường Bến Nghé")
  await page.getByLabel("Ghi chú").fill("Hồ sơ kiểm thử giao diện")
  await page.getByLabel("Trạng thái làm việc").selectOption("suspended")
  await page.getByRole("alertdialog").getByRole("button", { name: "Xác nhận" }).click()
  await page.getByRole("button", { name: "Lưu", exact: true }).click()
  await expect(managerRow).toContainText("Tạm ngưng")
  await expect(ownerMain.locator("#employee-detail")).toContainText("15/4/1992")
  await expect(ownerMain.locator("#employee-detail")).toContainText("Thành phố Hồ Chí Minh")

  const staffRow = ownerMain.locator("tr").filter({ hasText: "catalog-e2e-staff" }).first()
  await staffRow.click()
  await ownerMain.locator("#employee-detail").getByRole("button", { name: "Cập nhật", exact: true }).click()
  await page.getByLabel("Trạng thái làm việc").selectOption("deactivated")
  await page.getByRole("alertdialog").getByRole("button", { name: "Xác nhận" }).click()
  await page.getByRole("button", { name: "Lưu", exact: true }).click()
  await expect(staffRow).toContainText("Đã vô hiệu hóa")

  const createdEmployeeCode = `owner-ui-${Date.now()}`
  await page.getByRole("button", { name: "Nhân viên", exact: true }).click()
  const createDialog = page.getByRole("dialog")
  const createDialogBox = await createDialog.boundingBox()
  expect(createDialogBox?.width ?? 0).toBeGreaterThan(900)
  await page.locator("#employee-code").fill(createdEmployeeCode)
  await page.locator("#employee-name").fill("Nhân viên kiểm thử giao diện")
  await createDialog.getByLabel("Số điện thoại").fill("0901234567")
  await createDialog.getByLabel("Ngày sinh").fill("1995-06-20")
  await createDialog.getByLabel("Giới tính").selectOption("other")
  await createDialog.getByLabel("Địa chỉ").fill("99 Lê Lợi")
  await createDialog.getByLabel("Tỉnh/Thành phố").fill("Đà Nẵng")
  await createDialog.getByLabel("Quận/Huyện").fill("Hải Châu")
  await createDialog.getByLabel("Phường/Xã/Đặc khu").fill("Hải Châu")
  await createDialog.getByLabel("Ghi chú").fill("Tạo mới từ modal ngang")
  await page.locator("#employee-password").fill("owner ui password 2026")
  await page.locator("#employee-password-confirmation").fill("owner ui password 2026")
  await page.getByRole("button", { name: "Lưu", exact: true }).click()
  await expect(page.getByRole("status")).toContainText("Thêm nhân viên thành công.")
  await page.reload()
  const createdRow = ownerMain.locator("tr").filter({ hasText: createdEmployeeCode }).first()
  await expect(createdRow).toBeVisible()
  await createdRow.click()
  await expect(ownerMain.locator("#employee-detail")).toContainText("99 Lê Lợi")

  expect(consoleErrors).toEqual([])
  expect(pageErrors).toEqual([])
})
