import { expect, test, type Locator } from "@playwright/test"

import { refreshPosAuthorization, seedCatalogFixture, signInAs } from "./catalog-test-support"

async function expectCircularButton(button: Locator) {
  await expect(button).toBeVisible()
  const metrics = await button.evaluate((element) => {
    const style = getComputedStyle(element)
    const rect = element.getBoundingClientRect()
    return {
      width: rect.width,
      height: rect.height,
      radius: Number.parseFloat(style.borderTopLeftRadius),
      title: element.getAttribute("title"),
      ariaLabel: element.getAttribute("aria-label"),
    }
  })

  expect(Math.abs(metrics.width - metrics.height)).toBeLessThanOrEqual(0.5)
  expect(metrics.radius).toBeGreaterThanOrEqual(Math.min(metrics.width, metrics.height) / 2)
  expect(metrics.title).toBeTruthy()
  expect(metrics.ariaLabel).toBeTruthy()
}

test("POS icon-only add buttons stay circular across supported viewports", async ({ page }, testInfo) => {
  const fixture = seedCatalogFixture()
  await signInAs(page, fixture, fixture.username)

  for (const viewport of [
    { width: 1440, height: 900 },
    { width: 1280, height: 800 },
    { width: 768, height: 1024 },
    { width: 390, height: 844 },
  ]) {
    await page.setViewportSize(viewport)
    await page.goto("/pos")
    await refreshPosAuthorization(page)

    await expectCircularButton(page.getByRole("button", { name: "Mở đơn mới" }))
    await page.getByRole("button", { name: "Mở đơn mới" }).click()
    await expectCircularButton(page.getByRole("button", { name: "Thêm khách hàng" }))

    await page.screenshot({
      path: testInfo.outputPath(`pos-icon-add-${viewport.width}x${viewport.height}.png`),
      fullPage: true,
    })
  }
})
