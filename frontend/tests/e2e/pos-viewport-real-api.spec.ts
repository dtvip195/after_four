import { expect, test } from "@playwright/test"

import { refreshPosAuthorization, seedCatalogFixture, signIn } from "./catalog-test-support"

test("POS panels scroll independently above the viewport footer", async ({ page }, testInfo) => {
  test.setTimeout(180_000)
  const fixture = seedCatalogFixture()
  await signIn(page, fixture)
  await refreshPosAuthorization(page)
  await ensureCashSessionOpen(page)
  await page.goto("/pos")
  await page.getByRole("button", { name: "Mở đơn mới" }).click()
  for (let index = 1; index <= 10; index += 1) {
    const name = `Paginated Product ${String(index).padStart(3, "0")}`
    await page.getByLabel("Tìm món").fill(name)
    const added = page.waitForResponse((response) => response.request().method() === "POST" &&
      /\/orders\/[^/]+\/items$/.test(new URL(response.url()).pathname))
    await page.getByRole("button").filter({ hasText: name }).click()
    expect((await added).status()).toBe(201)
    await expect(page.getByRole("button", { name: `Tăng ${name}` })).toBeEnabled()
  }
  await page.getByLabel("Tìm món").clear()
  const menu = page.getByRole("region", { name: "Thực đơn thương mại" })
  const order = page.getByRole("complementary", { name: "Đơn hiện tại" })
  for (const viewport of [{ width: 1440, height: 900 }, { width: 1280, height: 800 },
    { width: 768, height: 1024 }, { width: 390, height: 844 }]) {
    await page.setViewportSize(viewport)
    const dimensions = await page.evaluate(() => {
      const menu = document.querySelector<HTMLElement>("[aria-label='Thực đơn thương mại']")!
      const order = document.querySelector<HTMLElement>("[aria-label='Đơn hiện tại']")!
      const menuScroll = menu.querySelector<HTMLElement>(".pos-menu-scroll")!
      const orderScroll = order.querySelector<HTMLElement>(".pos-order-workspace:not([hidden]) .pos-order-card-content")!
      const footer = document.querySelector<HTMLElement>("main footer")!
      const header = document.querySelector<HTMLElement>("header")!
      const rect = (element: HTMLElement) => element.getBoundingClientRect().toJSON()
      const workspace = document.querySelector<HTMLElement>(".pos-workspace")!
      return { menu: rect(menu), order: rect(order), footer: rect(footer), header: rect(header),
        width: document.documentElement.clientWidth, scrollWidth: document.documentElement.scrollWidth,
        workspaceHeight: workspace.scrollHeight,
        height: window.innerHeight, menuScrollable: menuScroll.scrollHeight > menuScroll.clientHeight,
        orderScrollable: orderScroll.scrollHeight > orderScroll.clientHeight }
    })
    expect(dimensions.scrollWidth).toBeLessThanOrEqual(dimensions.width)
    expect(dimensions.workspaceHeight).toBeLessThanOrEqual(dimensions.height)
    expect(dimensions.menu.top).toBeGreaterThanOrEqual(dimensions.header.bottom - 1)
    expect(dimensions.order.top).toBeGreaterThanOrEqual(dimensions.header.bottom - 1)
    expect(dimensions.menu.bottom).toBeLessThanOrEqual(dimensions.footer.top + 1)
    expect(dimensions.order.bottom).toBeLessThanOrEqual(dimensions.footer.top + 1)
    expect(Math.abs(dimensions.menu.height - dimensions.order.height)).toBeLessThanOrEqual(1)
    expect(dimensions.footer.bottom).toBeLessThanOrEqual(dimensions.height)
    expect(dimensions.height - dimensions.footer.bottom).toBeLessThanOrEqual(20)
    expect(dimensions.menuScrollable).toBe(true)
    expect(dimensions.orderScrollable).toBe(true)
    const menuScroll = menu.locator(".pos-menu-scroll")
    const orderScroll = order.locator(".pos-order-workspace:not([hidden]) .pos-order-card-content")
    await menuScroll.evaluate((element) => { element.scrollTop = 0 })
    await orderScroll.evaluate((element) => { element.scrollTop = 0 })
    await page.screenshot({ path: testInfo.outputPath(`pos-${viewport.width}.png`) })
    await menuScroll.evaluate((element) => { element.scrollTop = element.scrollHeight })
    expect(await menuScroll.evaluate((element) => element.scrollTop)).toBeGreaterThan(0)
    expect(await orderScroll.evaluate((element) => element.scrollTop)).toBe(0)
    if (viewport.width === 1440) await page.screenshot({ path: testInfo.outputPath("menu-scrolled.png") })
    await orderScroll.evaluate((element) => { element.scrollTop = element.scrollHeight })
    expect(await orderScroll.evaluate((element) => element.scrollTop)).toBeGreaterThan(0)
    await expect(order.getByRole("button", { name: /^Thanh toán/ })).toBeInViewport()
    const footerAfterScroll = await page.locator("main footer").boundingBox()
    expect(footerAfterScroll).not.toBeNull()
    expect(Math.abs(footerAfterScroll!.y - dimensions.footer.top)).toBeLessThanOrEqual(1)
    if (viewport.width === 1440) await page.screenshot({ path: testInfo.outputPath("pos-scrolled.png") })
  }
  await order.getByRole("button", { name: "Định giá lại" }).click()
  await order.getByRole("button", { name: /^Thanh toán/ }).click()
  await page.getByRole("dialog").getByRole("button", { name: /^Thanh toán/ }).click()
  const payment = order.locator('[role="status"]:visible').filter({ hasText: "Thanh toán được xác nhận" })
  await expect(payment).toBeVisible()
  for (const viewport of [{ width: 1440, height: 900 }, { width: 1280, height: 800 },
    { width: 768, height: 1024 }, { width: 390, height: 844 }]) {
    await page.setViewportSize(viewport)
    await order.locator(".pos-order-scroll").evaluate((element) => { element.scrollTop = element.scrollHeight })
    await expect(payment).toBeInViewport()
    const buttonBox = await payment.boundingBox()
    const footerBox = await page.locator("main footer").boundingBox()
    expect(buttonBox).not.toBeNull()
    expect(footerBox).not.toBeNull()
    expect(buttonBox!.y + buttonBox!.height).toBeLessThanOrEqual(footerBox!.y)
  }
})

async function ensureCashSessionOpen(page: import("@playwright/test").Page) {
  await page.goto("/cash")
  const open = page.getByRole("button", { name: "Mở ca" })
  const count = page.getByRole("button", { name: "Ghi kiểm đếm" })
  await expect(open.or(count)).toBeEnabled()
  if (!(await count.isVisible().catch(() => false))) {
    await page.getByLabel("Số tiền thực đếm").fill("0")
    await page.getByLabel("Lý do / ghi chú bằng chứng").fill("Mở ca tiền mặt cho bài kiểm tra nghiệm thu")
    await open.click()
  }
  await expect(count).toBeVisible()
}
