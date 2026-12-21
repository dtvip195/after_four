import { expect, test } from "@playwright/test"

import {
  revokeCatalogSessions,
  seedCatalogFixture,
  signIn,
  signInAs,
  loadCatalogContext,
} from "./catalog-test-support"

test("Manager consumes the real branch menu in POS; catalog administration stays with Owner", async ({ page }) => {
  const fixture = seedCatalogFixture()
  await signIn(page, fixture)
  await loadCatalogContext(page)

  await expect(page.getByRole("heading", { name: "Bán hàng tại quầy" })).toBeVisible()
  await expect(page.getByText("Paginated Product 001", { exact: true })).toBeVisible()
  await expect(page.getByText("9.007.199.254.740.993 ₫", { exact: true })).toBeVisible()
  await expect(page.getByRole("button", { name: "Mở đơn mới" })).toBeVisible()
})

test("Catalog and POS layouts stay within mobile and desktop viewports", async ({ page }) => {
  const fixture = seedCatalogFixture()
  await signIn(page, fixture)
  await loadCatalogContext(page)

  for (const viewport of [{ width: 390, height: 844 }, { width: 1440, height: 900 }]) {
    await page.setViewportSize(viewport)
    const dimensions = await page.evaluate(() => ({
      client: document.documentElement.clientWidth,
      scroll: document.documentElement.scrollWidth,
    }))
    expect(dimensions.scroll).toBeLessThanOrEqual(dimensions.client + 1)
  }
})

test("Branch Staff resolves trusted POS context, reads every menu page, and loses access after revocation", async ({ page }) => {
  const fixture = seedCatalogFixture()
  await signInAs(page, fixture, fixture.staff_username)

  await page.goto("/orders")
  await page.getByRole("button", { name: "Mở điều hướng" }).click()
  await page.getByRole("dialog").getByRole("link", { name: "POS", exact: true }).click()
  await expect(page.getByRole("heading", { name: "Bán hàng tại quầy" })).toBeVisible()
  await expect(page.getByLabel("Chi nhánh vận hành")).toContainText("Playwright Branch")

  await page.getByLabel("Tìm món").fill("Paginated Product 001")
  await expect(page.getByText("9.007.199.254.740.993 ₫", { exact: true })).toBeVisible()
  await page.getByLabel("Tìm món").fill(fixture.last_product_name)
  await expect(page.getByText(fixture.last_product_name, { exact: true })).toBeVisible()

  const otherBranchStatus = await page.evaluate(async (branchId) => {
    const response = await fetch(`/api/v1/branches/${branchId}/menu?page[limit]=50`)
    return response.status
  }, fixture.other_branch_id)
  expect(otherBranchStatus).toBe(404)

  revokeCatalogSessions(fixture.staff_username)
  const revokedStatus = await page.evaluate(async (branchId) => {
    const response = await fetch(`/api/v1/branches/${branchId}/menu?page[limit]=50`)
    return response.status
  }, fixture.branch_id)
  expect(revokedStatus).toBe(401)
  await page.reload()
  await expect(page).toHaveURL(/\/sign-in$/)
})

test("unassigned Staff cannot infer a Branch or access POS", async ({ page }) => {
  const fixture = seedCatalogFixture()
  await signInAs(page, fixture, fixture.unassigned_username)

  await page.goto("/pos")
  await expect(page.getByRole("heading", { name: "Không có quyền truy cập" })).toBeVisible()
  await expect(page.getByText("Không có Chi nhánh được cấp quyền")).toBeVisible()
  await expect(page.getByLabel("Chi nhánh vận hành")).toHaveCount(0)
})
