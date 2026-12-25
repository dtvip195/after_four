import { expect, test } from "@playwright/test"

import { refreshPosAuthorization, seedCatalogFixture, signIn } from "./catalog-test-support"

test("a stale Order mutation reconciles the authoritative version without retrying", async ({ page }) => {
  const fixture = seedCatalogFixture()
  await signIn(page, fixture)
  await refreshPosAuthorization(page)
  await page.goto("/pos")
  await page.getByRole("button", { name: "Mở đơn mới" }).click()
  await page.getByLabel("Tìm món").fill("Paginated Product 001")
  const itemResponse = page.waitForResponse((response) => (
    response.request().method() === "POST" && new URL(response.url()).pathname.endsWith("/items")
  ))
  await page.getByRole("button").filter({ hasText: "Paginated Product 001" }).click()
  expect((await itemResponse).status()).toBe(201)
  await expect(page.getByRole("button", { name: "Tăng Paginated Product 001" })).toBeVisible()

  const orderId = new URL(page.url()).searchParams.get("order")
  if (!orderId) throw new Error("Draft URL did not contain the created order id")
  const csrf = await page.evaluate(() => sessionStorage.getItem("after-four.csrf-token"))
  if (!csrf) throw new Error("CSRF evidence unavailable")
  const externalReprice = await page.evaluate(async ({ branchId, currentOrderId, token }) => {
    const current = await fetch(`/api/v1/branches/${branchId}/orders/${currentOrderId}`, { credentials: "include" })
    const currentBody = await current.json() as { data?: { version?: number } }
    const currentVersion = currentBody.data?.version
    if (typeof currentVersion !== "number") throw new Error("Current Order version unavailable")
    const response = await fetch(`/api/v1/branches/${branchId}/orders/${currentOrderId}/pricing`, {
      method: "POST",
      credentials: "include",
      headers: {
        Accept: "application/json",
        "Idempotency-Key": crypto.randomUUID(),
        "If-Match": `"v${currentVersion}"`,
        "X-CSRF-Token": token,
      },
    })
    const body = await response.json() as { data?: { version?: number } }
    return { status: response.status, version: body.data?.version }
  }, { branchId: fixture.branch_id, currentOrderId: orderId, token: csrf })
  expect(externalReprice.status).toBe(200)
  expect(externalReprice.version).toBeGreaterThan(1)

  let quantityRequests = 0
  page.on("request", (request) => {
    if (request.method() === "PATCH" && new URL(request.url()).pathname.includes(`/orders/${orderId}/items/`)) {
      quantityRequests += 1
    }
  })
  const staleResponse = page.waitForResponse((response) => (
    response.request().method() === "PATCH" && new URL(response.url()).pathname.includes(`/orders/${orderId}/items/`)
  ))
  const reconciliationResponse = page.waitForResponse((response) => (
    response.request().method() === "GET" && new URL(response.url()).pathname.endsWith(`/orders/${orderId}`)
  ))
  await page.getByRole("button", { name: "Tăng Paginated Product 001" }).click()
  expect((await staleResponse).status()).toBe(409)
  expect((await reconciliationResponse).status()).toBe(200)
  // Order number/version are already represented by the selected order tab;
  // the order body intentionally does not duplicate that header metadata.
  await expect(page.locator("[aria-label='Nội dung đơn đang chọn']:visible").getByText(/Phiên bản/)).toHaveCount(0)
  await expect(page.getByRole("alert").filter({ hasText: "Không thể hoàn tất" })).toBeVisible()
  await expect(page.getByRole("status", { name: "Số lượng Paginated Product 001" })).toHaveText("1")
  expect(quantityRequests).toBe(1)
})

test("sequential pricing and quantity intents use the committed Order version", async ({ page }) => {
  const fixture = seedCatalogFixture()
  await signIn(page, fixture)
  await refreshPosAuthorization(page)
  await page.goto("/pos")
  await page.getByRole("button", { name: "Mở đơn mới" }).click()
  await page.getByLabel("Tìm món").fill("Paginated Product 001")
  const itemResponse = page.waitForResponse((response) => (
    response.request().method() === "POST" && new URL(response.url()).pathname.endsWith("/items")
  ))
  await page.getByRole("button").filter({ hasText: "Paginated Product 001" }).click()
  expect((await itemResponse).status()).toBe(201)

  const versions: string[] = []
  page.on("request", (request) => {
    if (request.method() !== "POST" && request.method() !== "PATCH") return
    const pathname = new URL(request.url()).pathname
    if (!pathname.includes("/pricing") && !pathname.includes("/items/")) return
    const version = request.headers()["if-match"]
    if (version) versions.push(version)
  })

  const orderId = new URL(page.url()).searchParams.get("order")
  if (!orderId) throw new Error("Draft URL did not contain the created order id")
  const csrf = await page.evaluate(() => sessionStorage.getItem("after-four.csrf-token"))
  if (!csrf) throw new Error("CSRF evidence unavailable")
  const current = await page.evaluate(async ({ branchId, currentOrderId, token }) => {
    const response = await fetch(`/api/v1/branches/${branchId}/orders/${currentOrderId}`, { credentials: "include" })
    const body = await response.json() as { data?: { version?: number } }
    const version = body.data?.version
    if (typeof version !== "number") throw new Error("Current Order version unavailable")
    const pricing = await fetch(`/api/v1/branches/${branchId}/orders/${currentOrderId}/pricing`, {
      method: "POST",
      credentials: "include",
      headers: {
        Accept: "application/json",
        "Idempotency-Key": crypto.randomUUID(),
        "If-Match": `"v${version}"`,
        "X-CSRF-Token": token,
      },
    })
    return pricing.status
  }, { branchId: fixture.branch_id, currentOrderId: orderId, token: csrf })
  expect(current).toBe(200)
  await page.reload()
  await expect(page.getByRole("button", { name: "Tăng Paginated Product 001" })).toBeEnabled()
  await page.getByRole("button", { name: "Tăng Paginated Product 001" }).click()
  await expect(page.getByRole("status", { name: "Số lượng Paginated Product 001" })).toHaveText("2")

  expect(versions).toHaveLength(2)
  expect(versions[1]).not.toBe(versions[0])
})
