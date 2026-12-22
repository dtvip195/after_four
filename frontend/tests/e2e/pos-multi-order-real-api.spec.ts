import { expect, test, type Page } from "@playwright/test"

import { refreshPosAuthorization, seedCatalogFixture, signIn } from "./catalog-test-support"

const firstProduct = "Paginated Product 001"
const secondProduct = "Paginated Product 002"

async function selectProduct(page: Page, name: string) {
  await page.getByLabel("Tìm món").fill(name)
  await page.getByRole("region", { name: "Thực đơn thương mại" }).getByRole("button").filter({ hasText: name }).click()
}

function selectedOrder(page: Page) {
  return new URL(page.url()).searchParams.get("order")
}

test("aggregates three repeated clicks into one authoritative line after reload", async ({ page }, testInfo) => {
  const fixture = seedCatalogFixture()
  await signIn(page, fixture)
  await refreshPosAuthorization(page)
  await page.goto("/pos")

  const menu = page.getByRole("region", { name: "Thực đơn thương mại" })
  const panel = page.getByRole("complementary", { name: "Đơn hiện tại" })
    .locator("[aria-label='Nội dung đơn đang chọn']:visible")
  await page.getByLabel("Tìm món").fill(firstProduct)
  const product = menu.getByRole("button").filter({ hasText: firstProduct })
  await product.click()
  await product.click()
  await product.click()

  await expect(panel.getByLabel(`Số lượng ${firstProduct}`)).toHaveText("3")
  await expect(panel.locator("[data-order-item]")).toHaveCount(1)
  await panel.getByRole("button", { name: "Ghi chú/Món thêm" }).click()
  const noteDialog = page.getByRole("dialog", { name: firstProduct })
  await noteDialog.getByLabel("Ghi chú").fill("Ít đá")
  await noteDialog.getByRole("button", { name: "Nóng", exact: true }).click()
  await page.screenshot({ path: testInfo.outputPath("item-note-modal-desktop.png") })
  await page.setViewportSize({ width: 390, height: 844 })
  await expect(page.getByRole("dialog", { name: firstProduct })).toBeVisible()
  await page.screenshot({ path: testInfo.outputPath("item-note-modal-mobile.png") })
  await page.setViewportSize({ width: 1440, height: 900 })
  await noteDialog.getByRole("button", { name: "Xác nhận", exact: true }).click()
  await expect(panel.getByText("Nóng · Ít đá")).toBeVisible()
  await expect(panel.getByLabel(`Số lượng ${firstProduct}`)).toHaveText("3")
  await expect(panel.locator("[data-order-item]")).toHaveCount(1)
  await page.reload()
  await expect(panel.getByLabel(`Số lượng ${firstProduct}`)).toHaveText("3")
  await expect(panel.locator("[data-order-item]")).toHaveCount(1)
  await expect(panel.getByText("Nóng · Ít đá")).toBeVisible()
  await expect(menu.getByRole("button").filter({ hasText: firstProduct })).toBeVisible()
  await page.screenshot({ path: testInfo.outputPath("line-quantity-3-desktop.png") })
})

test("POS keeps real drafts and in-flight operations independent across order tabs", async ({ page, request }, testInfo) => {
  test.setTimeout(90_000)
  const fixture = seedCatalogFixture()
  const browserErrors: string[] = []
  page.on("pageerror", (error) => browserErrors.push(error.message))
  page.on("console", (message) => { if (message.type() === "error") browserErrors.push(message.text()) })
  await signIn(page, fixture)
  await refreshPosAuthorization(page)
  await page.goto("/cash")
  const openCash = page.getByRole("button", { name: "Mở ca" })
  const countCash = page.getByRole("button", { name: "Ghi kiểm đếm" })
  await expect(openCash.or(countCash)).toBeEnabled()
  if (!(await countCash.isVisible().catch(() => false))) {
    await page.getByLabel("Số tiền thực đếm").fill("0")
    await page.getByLabel("Lý do / ghi chú bằng chứng").fill("Mở ca tiền mặt cho bài kiểm tra nhiều đơn")
    await openCash.click()
  }
  await expect(countCash).toBeVisible()
  await page.goto("/pos")
  const tabs = page.getByRole("group", { name: "Các đơn đang mở" })
  const panel = page.getByRole("complementary", { name: "Đơn hiện tại" }).locator("[aria-label='Nội dung đơn đang chọn']:visible")
  await expect(tabs.getByRole("button", { name: "Đơn mới 1", exact: true })).toHaveAttribute("aria-pressed", "true")
  expect(selectedOrder(page)).toBeNull()

  await selectProduct(page, firstProduct)
  await expect(panel.getByLabel(`Số lượng ${firstProduct}`)).toHaveText("1")
  await expect(panel.locator("[data-order-item]")).toBeFocused()
  await expect.poll(() => selectedOrder(page)).toBeTruthy()
  const idA = selectedOrder(page)!
  const tabA = await tabs.locator("button[aria-pressed=true]").innerText()

  await tabs.getByRole("button", { name: "Mở đơn mới" }).click()
  await expect.poll(() => selectedOrder(page)).not.toBe(idA)
  await expect.poll(() => selectedOrder(page)).toBeTruthy()
  const idB = selectedOrder(page)!
  const tabB = await tabs.locator("button[aria-pressed=true]").innerText()
  await page.getByRole("checkbox", { name: "Thêm ghi chú cho món" }).check()
  await selectProduct(page, secondProduct)
  await panel.getByLabel("Ghi chú").fill("Ít đá")
  await panel.getByRole("button", { name: "Xác minh & thêm món" }).click()
  await expect(panel.getByLabel(`Số lượng ${secondProduct}`)).toHaveText("1")
  await expect(panel.getByText("Ít đá")).toBeVisible()
  await expect(panel.getByLabel(`Số lượng ${firstProduct}`)).toHaveCount(0)

  const urlA = new RegExp(`/orders/${idA}/items/[^/]+$`)
  let releaseA!: () => void
  const gateA = new Promise<void>((resolve) => { releaseA = resolve })
  let aStarted = false
  await page.route(urlA, async (route) => {
    if (route.request().method() !== "PATCH") return route.continue()
    const response = route.fetch()
    aStarted = true
    await gateA
    await route.fulfill({ response: await response })
  })
  try {
    await tabs.getByRole("button", { name: tabA, exact: true }).click()
    await panel.getByRole("button", { name: `Tăng ${firstProduct}` }).click()
    await expect.poll(() => aStarted).toBe(true)
    await tabs.getByRole("button", { name: tabB, exact: true }).click()
    const bMutation = page.waitForResponse((response) => response.request().method() === "PATCH" &&
      new URL(response.url()).pathname.includes(`/orders/${idB}/items/`))
    await panel.getByRole("button", { name: `Tăng ${secondProduct}` }).click()
    expect((await bMutation).status()).toBe(200)
    await expect(panel.getByLabel(`Số lượng ${secondProduct}`)).toHaveText("2")
    await expect(panel.getByLabel(`Số lượng ${firstProduct}`)).toHaveCount(0)
  } finally {
    releaseA()
  }
  await tabs.getByRole("button", { name: tabA, exact: true }).click()
  await expect(panel.getByLabel(`Số lượng ${firstProduct}`)).toHaveText("2")
  await expect(panel.getByLabel(`Số lượng ${secondProduct}`)).toHaveCount(0)
  await page.unroute(urlA)

  await panel.getByRole("button", { name: "Thêm khách hàng" }).click()
  const dialog = page.getByRole("dialog", { name: "Thêm khách hàng" })
  const phone = `090${String(Date.now() % 10000000).padStart(7, "0")}`
  await dialog.getByLabel("Tên khách hàng").fill("Khách kiểm thử đơn A")
  await dialog.getByLabel("Số điện thoại").fill(phone)
  await page.screenshot({ path: testInfo.outputPath("customer-modal.png") })
  const association = page.waitForResponse((response) => response.request().method() === "POST" &&
    response.url().endsWith(`/orders/${idA}/customer-association`))
  await dialog.getByRole("button", { name: "Lưu và liên kết" }).click()
  expect((await association).status()).toBe(200)
  await expect(panel.getByText(phone)).toBeVisible()
  await page.reload()
  await expect(panel.getByText(phone)).toBeVisible()
  await expect(tabs.getByRole("button", { name: tabB, exact: true })).toBeVisible()
  await expect(panel.getByLabel(`Số lượng ${firstProduct}`)).toHaveText("2")

  await tabs.getByRole("button", { name: tabB, exact: true }).click()
  await expect(panel.getByText(phone)).toHaveCount(0)
  await expect(panel.getByText("Ít đá")).toBeVisible()
  await expect(panel.getByLabel(`Số lượng ${secondProduct}`)).toHaveText("2")
  await panel.getByRole("textbox", { name: "Tìm khách hàng theo số điện thoại" }).fill(phone)
  await panel.getByRole("textbox", { name: "Tìm khách hàng theo số điện thoại" }).press("Enter")
  await expect(panel.getByRole("button", { name: new RegExp(phone) })).toBeVisible()

  await page.getByLabel("Tìm món").clear()
  for (const viewport of [{ width: 1440, height: 900 }, { width: 768, height: 1024 }, { width: 390, height: 844 }]) {
    await page.setViewportSize(viewport)
    await panel.evaluate((element) => { element.scrollTop = 0 })
    expect(await page.evaluate(() => document.documentElement.scrollWidth)).toBeLessThanOrEqual(viewport.width)
    await page.screenshot({ path: testInfo.outputPath(`orders-${viewport.width}.png`) })
  }
  for (const name of [tabB, tabA]) {
    await tabs.getByRole("button", { name, exact: true }).click()
    await panel.getByRole("button", { name: "Xác nhận đơn", exact: true }).click()
    await page.getByRole("alertdialog").getByRole("button", { name: "Xác nhận đơn" }).click()
    await expect(panel.getByRole("button", { name: "Xác nhận đủ tiền mặt" })).toBeEnabled()
  }
  const settleA = page.waitForResponse((response) => response.request().method() === "POST" &&
    response.url().endsWith(`/orders/${idA}/payment-attempts/cash-confirmations`))
  await panel.getByRole("button", { name: "Xác nhận đủ tiền mặt" }).click()
  await page.getByRole("alertdialog").getByRole("button", { name: "Xác nhận đã thu tiền" }).click()
  expect((await settleA).status()).toBe(201)
  await expect(panel.getByText("Thanh toán được xác nhận")).toBeVisible()
  await page.reload()
  await expect(panel.getByText("Thanh toán được xác nhận")).toBeVisible()

  await tabs.getByRole("button", { name: tabB, exact: true }).click()
  await expect(panel.getByRole("button", { name: "Xác nhận đủ tiền mặt" })).toBeEnabled()
  await expect(panel.getByText("Thanh toán được xác nhận")).toHaveCount(0)
  await tabs.getByRole("button", { name: `Đóng ${tabB}` }).click()
  await expect(tabs.getByRole("button", { name: tabB, exact: true })).toHaveCount(0)
  await expect(tabs.getByRole("button", { name: tabA, exact: true })).toHaveAttribute("aria-pressed", "true")

  const scopedRequest = page.context().request
  const url = `/api/v1/branches/${fixture.other_branch_id}/orders/${idA}`
  expect((await scopedRequest.get(url)).status()).toBe(404)
  expect([401, 403]).toContain((await request.get(`/api/v1/branches/${fixture.branch_id}/orders/${idA}`)).status())
  expect(browserErrors).toEqual([])
})

test("POS recovers a created draft when its receipt is lost without creating another", async ({ page }) => {
  const fixture = seedCatalogFixture()
  await signIn(page, fixture)
  await refreshPosAuthorization(page)
  await page.goto("/pos")
  const createPath = new RegExp(`/api/v1/branches/${fixture.branch_id}/orders$`)
  let creates = 0
  let committedId: string | undefined
  await page.route(createPath, async (route) => {
    if (route.request().method() !== "POST") return route.continue()
    creates += 1
    const response = await route.fetch()
    expect(response.status()).toBe(201)
    committedId = (await response.json() as { data: { id: string } }).data.id
    await route.abort("failed")
  })
  await selectProduct(page, firstProduct)
  await expect.poll(() => committedId).toBeTruthy()
  await expect.poll(() => selectedOrder(page)).toBe(committedId)
  await page.reload()
  await expect(page.getByText("Đơn chưa có món.", { exact: true })).toBeVisible()
  await selectProduct(page, firstProduct)
  await expect(page.getByLabel(`Số lượng ${firstProduct}`)).toHaveText("1")
  expect(selectedOrder(page)).toBe(committedId)
  expect(creates).toBe(1)
})
