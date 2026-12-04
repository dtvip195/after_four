import { expect, test } from "@playwright/test"

import { seedCatalogFixture, unlockCatalogContext } from "./catalog-test-support"

test("real Identity sign-in fails closed until action-bound MFA exists", async ({ page }) => {
  const fixture = seedCatalogFixture()

  await page.goto("/sign-in")
  await page.getByLabel("Organization ID").fill(fixture.organization_id)
  await page.getByLabel("Tên đăng nhập").fill(fixture.username)
  await page.getByLabel("Mật khẩu").fill("wrong password")
  await page.getByRole("button", { name: "Đăng nhập" }).click()
  await expect(page.getByRole("alert")).toContainText("Đăng nhập thất bại")

  await page.getByLabel("Mật khẩu").fill(fixture.password)
  await page.getByRole("button", { name: "Đăng nhập" }).click()
  await expect(page).toHaveURL(/\/menu$/)
  await expect(page.getByText("Cần xác thực tăng cường")).toBeVisible()

  await unlockCatalogContext(page, fixture)
  await expect(page.getByRole("heading", { name: "Menu thương mại" })).toBeVisible()

  await page.getByRole("button", { name: "Mở menu người dùng" }).click()
  await page.getByRole("menuitem", { name: "Đăng xuất" }).click()
  await expect(page).toHaveURL(/\/sign-in$/)
})

test("an expired or absent session redirects protected routes to sign-in", async ({ page }) => {
  await page.goto("/pos")
  await expect(page).toHaveURL(/\/sign-in$/)
  await expect(page.getByRole("heading", { name: "Đăng nhập vận hành" })).toBeVisible()
})
