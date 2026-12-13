import { expect, test } from "@playwright/test"

import {
  expireCatalogSessions,
  revokeCatalogSessions,
  seedCatalogFixture,
  signIn,
  unlockCatalogContext,
} from "./catalog-test-support"

test("the internal Design System requires an authenticated session", async ({ page }) => {
  const fixture = seedCatalogFixture()

  await page.goto("/design-system")
  await expect(page).toHaveURL(/\/sign-in$/)
  await signIn(page, fixture)
  await page.goto("/design-system")
  await expect(page.getByRole("heading", { name: "Component Showcase" })).toBeVisible()
})

test("real Identity sign-in fails closed until action-bound MFA exists", async ({ page }) => {
  const fixture = seedCatalogFixture()

  await page.goto("/sign-in")
  await page.getByLabel("Organization ID").fill(fixture.organization_id)
  await page.getByLabel("Tên đăng nhập").fill(fixture.username)
  await page.getByLabel("Mật khẩu").fill("wrong password")
  await page.getByRole("button", { name: "Đăng nhập", exact: true }).click()
  await expect(page.getByRole("alert")).toContainText("Đăng nhập thất bại")

  await page.getByLabel("Mật khẩu").fill(fixture.password)
  await page.getByRole("button", { name: "Đăng nhập", exact: true }).click()
  await expect(page).toHaveURL(/\/menu$/)
  await expect(page.getByText("Cần xác thực tăng cường")).toBeVisible()

  await unlockCatalogContext(page, fixture)
  await expect(page.getByRole("heading", { name: "Menu thương mại" })).toBeVisible()

  await page.getByRole("button", { name: "Mở menu người dùng" }).click()
  await page.getByRole("menuitem", { name: "Đăng xuất" }).click()
  await expect(page).toHaveURL(/\/sign-in$/)
})

test("a real authenticated session is rejected on its next protected request after revocation", async ({ page }) => {
  const fixture = seedCatalogFixture()
  await signIn(page, fixture)
  await unlockCatalogContext(page, fixture)
  await expect(page.getByRole("heading", { name: "Menu thương mại" })).toBeVisible()

  revokeCatalogSessions(fixture.username)
  const status = await page.evaluate(async ({ brandId, branchId }) => {
    const response = await fetch(
      `/api/v1/brands/${brandId}/catalog-administration?branch_id=${branchId}`
    )
    return response.status
  }, { brandId: fixture.brand_id, branchId: fixture.branch_id })
  expect(status).toBe(401)

  await page.reload()
  await expect(page).toHaveURL(/\/sign-in$/)
  await expect(page.getByRole("heading", { name: "Đăng nhập vận hành" })).toBeVisible()
  await expect(page.getByRole("heading", { name: "Menu thương mại" })).toHaveCount(0)
})

test("a real authenticated session is rejected on its next protected request after expiry", async ({ page }) => {
  const fixture = seedCatalogFixture()
  await signIn(page, fixture)
  await unlockCatalogContext(page, fixture)
  await expect(page.getByRole("heading", { name: "Menu thương mại" })).toBeVisible()

  expireCatalogSessions(fixture.username)
  const status = await page.evaluate(async ({ brandId, branchId }) => {
    const response = await fetch(
      `/api/v1/brands/${brandId}/catalog-administration?branch_id=${branchId}`
    )
    return response.status
  }, { brandId: fixture.brand_id, branchId: fixture.branch_id })
  expect(status).toBe(401)

  await page.reload()
  await expect(page).toHaveURL(/\/sign-in$/)
  await expect(page.getByRole("heading", { name: "Đăng nhập vận hành" })).toBeVisible()
  await expect(page.getByRole("heading", { name: "Menu thương mại" })).toHaveCount(0)
})
