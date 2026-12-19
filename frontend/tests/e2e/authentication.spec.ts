import { expect, test } from "@playwright/test"

import {
  expireCatalogSessions,
  revokeCatalogSessions,
  seedCatalogFixture,
  signIn,
  loadCatalogContext,
} from "./catalog-test-support"

test("the internal Design System requires an authenticated session", async ({ page }) => {
  const fixture = seedCatalogFixture()

  await page.goto("/design-system")
  await expect(page).toHaveURL(/\/sign-in$/)
  await signIn(page, fixture)
  await page.goto("/design-system")
  await expect(page.getByRole("heading", { name: "Bộ mẫu thành phần" })).toBeVisible()
})

test("real workforce sign-in uses password authentication and Permission Profile authority", async ({ page }) => {
  const fixture = seedCatalogFixture()

  await page.goto("/sign-in")
  await page.getByLabel("Mã thương hiệu").fill(fixture.brand_id)
  await page.getByLabel("Tên đăng nhập").fill(fixture.username)
  await page.getByLabel("Mật khẩu").fill("wrong password")
  await page.getByRole("button", { name: "Đăng nhập", exact: true }).click()
  await expect(page.getByRole("alert")).toContainText("Đăng nhập thất bại")

  await page.getByLabel("Mật khẩu").fill(fixture.password)
  await page.getByRole("button", { name: "Đăng nhập", exact: true }).click()
  await expect(page).toHaveURL(/\/menu$/)
  await loadCatalogContext(page)
  await expect(page.getByRole("heading", { name: "Thực đơn thương mại" })).toBeVisible()
  await expect(page.getByText("Cần xác thực tăng cường")).toHaveCount(0)

  await page.getByRole("button", { name: "Mở danh sách người dùng" }).click()
  await page.getByRole("menuitem", { name: "Đăng xuất" }).click()
  await expect(page).toHaveURL(/\/sign-in$/)
})

test("a real authenticated session is rejected on its next protected request after revocation", async ({ page }) => {
  const fixture = seedCatalogFixture()
  await signIn(page, fixture)
  await loadCatalogContext(page)
  await expect(page.getByRole("heading", { name: "Thực đơn thương mại" })).toBeVisible()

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
  await expect(page.getByRole("heading", { name: "Thực đơn thương mại" })).toHaveCount(0)
})

test("a real authenticated session is rejected on its next protected request after expiry", async ({ page }) => {
  const fixture = seedCatalogFixture()
  await signIn(page, fixture)
  await loadCatalogContext(page)
  await expect(page.getByRole("heading", { name: "Thực đơn thương mại" })).toBeVisible()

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
  await expect(page.getByRole("heading", { name: "Thực đơn thương mại" })).toHaveCount(0)
})

test("a session bootstrap response that started before sign-in cannot clear the new session", async ({ page }) => {
  const fixture = seedCatalogFixture()
  let holdBootstrap = true
  let releaseBootstrap: (() => void) | undefined
  let capturedBootstrap: (() => void) | undefined
  const bootstrapResponseReady = new Promise<void>((resolve) => { capturedBootstrap = resolve })
  const bootstrapRelease = new Promise<void>((resolve) => { releaseBootstrap = resolve })

  await page.route("**/api/v1/auth/session", async (route) => {
    if (route.request().method() !== "GET" || !holdBootstrap || capturedBootstrap === undefined) {
      await route.continue()
      return
    }

    holdBootstrap = false
    const response = await route.fetch()
    capturedBootstrap()
    capturedBootstrap = undefined
    await bootstrapRelease
    await route.fulfill({ response })
  })

  await page.goto("/sign-in")
  await bootstrapResponseReady
  await page.getByLabel("Mã thương hiệu").fill(fixture.brand_id)
  await page.getByLabel("Tên đăng nhập").fill(fixture.username)
  await page.getByLabel("Mật khẩu").fill(fixture.password)
  await page.getByRole("button", { name: "Đăng nhập", exact: true }).click()
  await expect(page).toHaveURL(/\/(menu|pos|notifications)$/)

  releaseBootstrap?.()
  await page.waitForTimeout(100)
  await expect(page).toHaveURL(/\/(menu|pos|notifications)$/)
  await expect(page.getByRole("heading", { name: "Thực đơn thương mại" })).toBeVisible()
})
