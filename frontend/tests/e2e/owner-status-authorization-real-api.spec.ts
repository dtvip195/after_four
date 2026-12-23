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

async function confirm(page: Page, row: Locator, action: string) {
  await row.getByRole("button", { name: action, exact: true }).click()
  await page.getByRole("alertdialog").getByRole("button", { name: "Xác nhận", exact: true }).click()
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

test("Owner changes Branch and Manager/Staff status; Manager and Staff are read-only and denied by API", async ({ page }) => {
  const fixture = seedCatalogFixture()
  const consoleErrors: string[] = []
  const pageErrors: string[] = []
  page.on("console", (message) => {
    if (message.type() === "error" && !message.text().includes("401 (Unauthorized)")) consoleErrors.push(message.text())
  })
  page.on("pageerror", (error) => pageErrors.push(error.message))

  await signInOwner(page, fixture)
  await page.goto("/owner/administration")
  await expect(page.locator("#owner-branches").getByText("Playwright Branch", { exact: true })).toBeVisible()

  const branchRow = page.locator("#owner-branches").getByText("Playwright Branch", { exact: true }).locator("..").locator("..")
  await confirm(page, branchRow, "Tạm ngưng chi nhánh")
  await expect(branchRow).toContainText("Tạm ngưng")
  await confirm(page, branchRow, "Kích hoạt chi nhánh")
  await expect(branchRow).toContainText("Đang hoạt động")

  const managerRow = page.getByText("catalog-e2e-manager", { exact: true }).locator("..").locator("..")
  await confirm(page, managerRow, "Tạm ngưng tài khoản")
  await expect(managerRow).toContainText("Tạm ngưng")
  await confirm(page, managerRow, "Kích hoạt tài khoản")
  await expect(managerRow).toContainText("Đang hoạt động")

  const staffRow = page.getByText("catalog-e2e-staff", { exact: true }).locator("..").locator("..")
  await confirm(page, staffRow, "Vô hiệu hóa tài khoản")
  await expect(staffRow).toContainText("Đã vô hiệu hóa")
  await confirm(page, staffRow, "Kích hoạt tài khoản")
  await expect(staffRow).toContainText("Đang hoạt động")

  for (const [username, accountId] of [
    [fixture.username, "catalog-e2e-manager"],
    [fixture.staff_username, "catalog-e2e-staff"],
  ] as const) {
    await page.context().clearCookies()
    await page.evaluate(() => { localStorage.clear(); sessionStorage.clear() })
    await signInAs(page, fixture, username)
    await page.goto("/owner/administration")
    await expect(page).toHaveURL(/\/owner\/sign-in$/)

    const branchDenied = await directOwnerMutationStatus(
      page,
      `/api/v1/owner/brand/branches/${fixture.branch_id}/status`,
    )
    const accountDenied = await directOwnerMutationStatus(
      page,
      `/api/v1/owner/brand/accounts/${accountId}/status`,
    )
    expect(branchDenied).toEqual({ status: 401, code: "authentication_required" })
    expect(accountDenied).toEqual({ status: 401, code: "authentication_required" })
  }

  expect(consoleErrors).toEqual([])
  expect(pageErrors).toEqual([])
})
