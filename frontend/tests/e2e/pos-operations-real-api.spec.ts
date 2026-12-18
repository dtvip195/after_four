import { expect, test } from "@playwright/test"
import { messages } from "@after-four/contracts"

import {
  drainPreparationDispatches,
  refreshPosAuthorization,
  seedCatalogFixture,
  signIn,
  signInAs,
} from "./catalog-test-support"

test("Manager persists a Cash Session lifecycle across a browser reload", async ({ page }) => {
  const fixture = seedCatalogFixture()
  await signIn(page, fixture)
  await refreshPosAuthorization(page)

  await page.goto("/cash")
  await ensureCashSessionClosed(page)
  await page.getByRole("button", { name: "Mở ca" }).click()
  await expect(page.getByText("Ca tiền mặt đã mở.")).toBeVisible()

  await page.reload()
  await expect(page.getByText("Đang mở", { exact: true })).toBeVisible()
  await page.getByRole("button", { name: "Ghi kiểm đếm" }).click()
  await page.getByRole("button", { name: "Đóng ca" }).click()
  await expect(page.getByText("Ca tiền mặt đã đóng.")).toBeVisible()
  await expect(page.getByText("Đã đóng", { exact: true })).toBeVisible()
  await page.reload()
  await expect(page.getByText("Chưa mở", { exact: true })).toBeVisible()
})

test("Managers complete cash settlement, Preparation execution, refund, and bank reconciliation", async ({ page }) => {
  test.setTimeout(180_000)
  const fixture = seedCatalogFixture()
  await signIn(page, fixture)
  await refreshPosAuthorization(page)
  await ensureCashSessionOpen(page)

  const cashOrderNumber = await createAndConfirmOrder(page)
  const cashConfirmation = page.getByRole("button", { name: "Xác nhận đủ tiền mặt" })
  await cashConfirmation.click()
  await expect(page.getByRole("alertdialog")).toBeVisible()
  await page.keyboard.press("Escape")
  await expect(page.getByRole("alertdialog")).toHaveCount(0)
  await expect(cashConfirmation).toBeFocused()
  await cashConfirmation.click()
  await page.getByRole("alertdialog").getByRole("button", { name: "Xác nhận đã thu tiền" }).click()
  await expect(page.getByText("Thanh toán được xác nhận")).toBeVisible()

  drainPreparationDispatches(cashOrderNumber)
  await page.goto("/kitchen")
  await expect(page.getByRole("heading", { name: "Hàng đợi pha chế" })).toBeVisible()
  await page.getByRole("button").filter({ hasText: cashOrderNumber }).click()
  await page.getByRole("button", { name: "Bắt đầu" }).click()
  await page.getByRole("button", { name: "Hoàn tất món" }).click()
  await page.getByRole("button", { name: "Hoàn tất phiếu" }).click()
  await page.getByRole("alertdialog").getByRole("button", { name: "Hoàn tất phiếu" }).click()
  await expect(page.getByText("Hoàn tất", { exact: true }).last()).toBeVisible()

  await openOrder(page, cashOrderNumber)
  const refundCard = page.getByTestId("payment-refund-card")
  await refundCard.getByLabel("Số tiền hoàn theo đơn vị nhỏ nhất").fill("1000")
  await refundCard.getByRole("button", { name: "Yêu cầu hoàn tiền" }).click()
  await expect(refundCard.getByText("Đã yêu cầu", { exact: true })).toBeVisible()
  await page.reload()
  await expect(refundCard.getByText("Đã yêu cầu", { exact: true })).toBeVisible()
  await switchUser(page, fixture, fixture.reviewer_username)
  await openOrder(page, cashOrderNumber)
  await refundCard.getByRole("button", { name: "Phê duyệt" }).click()
  await page.getByRole("alertdialog").getByRole("button", { name: "Phê duyệt hoàn tiền" }).click()
  await expect(refundCard.getByText("Đã phê duyệt", { exact: true })).toBeVisible()
  await switchUser(page, fixture, fixture.username)
  await openOrder(page, cashOrderNumber)
  await refundCard.getByRole("button", { name: "Bắt đầu thực thi" }).click()
  await page.getByRole("alertdialog").getByRole("button", { name: "Bắt đầu thực thi" }).click()
  await expect(refundCard.getByText("Chờ thực thi", { exact: true })).toBeVisible()
  await refundCard.getByLabel("Tham chiếu bằng chứng đã hoàn").fill("cash-refund-receipt-001")
  await refundCard.getByRole("button", { name: "Xác nhận đã hoàn tiền" }).click()
  await page.getByRole("alertdialog").getByRole("button", { name: "Xác nhận đã hoàn tiền" }).click()
  await expect(refundCard.getByText("Thành công", { exact: true })).toBeVisible()
  await expect(page.getByText("Thực thi hoàn tiền", { exact: true }).first()).toBeVisible()

  const bankOrderNumber = await createAndConfirmOrder(page)
  await openOrder(page, bankOrderNumber)
  await page.getByLabel("Nguồn").click()
  await page.getByRole("option", { name: "Quan sát ngân hàng" }).click()
  await page.getByLabel("Tham chiếu ngoài").fill(`BANK-${Date.now()}`)
  await page.getByLabel("Bản tóm lược bằng chứng (SHA-256 dạng thập lục phân)").fill("b".repeat(64))
  const reconciliationCard = page.getByTestId("payment-reconciliation-card")
  await page.getByRole("button", { name: "Ghi nhận bằng chứng" }).click()
  await expect(reconciliationCard.getByRole("list", { name: "Hồ sơ đối soát đã lưu" })).toBeVisible()
  await page.reload()
  await expect(reconciliationCard.getByRole("listitem")).toHaveCount(1)
  await switchUser(page, fixture, fixture.reviewer_username)
  await openOrder(page, bankOrderNumber)
  await reconciliationCard.getByRole("button", { name: "Phê duyệt" }).click()
  await page.getByRole("alertdialog").getByRole("button", { name: "Phê duyệt đối soát" }).click()
  await expect(page.getByText("Đã thanh toán", { exact: true }).first()).toBeVisible()
  await expect(page.getByText("Quyết định đối soát", { exact: true }).first()).toBeVisible()
})

test("an unpaid cancellation executes without a Refund and survives reload", async ({ page }) => {
  const fixture = seedCatalogFixture()
  await signIn(page, fixture)
  await refreshPosAuthorization(page)
  const draft = await createDraftWithItem(page)

  await page.goto(`/orders?order=${draft.orderId}`)
  const recovery = page.getByTestId("operational-recovery-card")
  await recovery.getByLabel("Lý do vận hành").fill("Khách hàng đổi đơn trước khi pha chế")
  await recovery.getByRole("button", { name: "Hủy đơn" }).click()
  await expect(recovery.getByText("Đã thực thi", { exact: true })).toBeVisible()
  await expect(recovery.getByText("0 ₫", { exact: true })).toBeVisible()

  await page.reload()
  await expect(recovery.getByText("Đã thực thi", { exact: true })).toBeVisible()
  await recovery.getByRole("button", { name: "Đóng hồ sơ đã giải quyết" }).click()
  await expect(recovery.getByText("Đã đóng", { exact: true })).toBeVisible()
})

test("restricted Staff cannot elevate beyond its Permission Profile", async ({ page }) => {
  const fixture = seedCatalogFixture()
  await signIn(page, fixture)
  await refreshPosAuthorization(page)
  const orderNumber = await createAndConfirmOrder(page)

  await page.getByRole("button", { name: "Mở danh sách người dùng" }).click()
  await page.getByRole("menuitem", { name: "Đăng xuất" }).click()

  await signInAs(page, fixture, fixture.staff_username)
  await refreshPosAuthorization(page)
  await page.reload()
  await openOrder(page, orderNumber)
  const refundCard = page.getByTestId("payment-refund-card")
  await refundCard.getByLabel("Số tiền hoàn theo đơn vị nhỏ nhất").fill("1000")
  const [refundResponse] = await Promise.all([
    page.waitForResponse((response) => (
      response.request().method() === "POST"
      && new URL(response.url()).pathname.endsWith("/refunds")
    )),
    refundCard.getByRole("button", { name: "Yêu cầu hoàn tiền" }).click(),
  ])
  expect(refundResponse.status()).toBe(404)
  await expect(page.getByText(messages.common.errors.resource_not_found).last()).toBeVisible()
  await expect(refundCard.getByText("Chưa có yêu cầu hoàn tiền.")).toBeVisible()

  const otherBranchStatus = await page.evaluate(async (branchId) => {
    const response = await fetch(`/api/v1/branches/${branchId}/orders?page[limit]=30`)
    return response.status
  }, fixture.other_branch_id)
  expect(otherBranchStatus).toBe(404)
})

test("Manager prepares, finalizes, and reloads an immutable Daily Closing", async ({ context, page }) => {
  const fixture = seedCatalogFixture()
  await signIn(page, fixture)
  await refreshPosAuthorization(page)

  await page.goto("/daily-closing")
  await expect(page.getByRole("heading", { name: "Đối soát ngày vận hành" })).toBeVisible()
  const operatingDay = await findUnusedDailyClosingDay(page, fixture.branch_id)
  await page.getByLabel("Ngày vận hành").fill(operatingDay)
  await expect(page.getByText("Chưa có phiên bản.")).toBeVisible()
  await page.getByRole("button", { name: "Tạo bản tạm" }).click()
  const provisionalHeading = page.getByRole("heading", { name: /Phiên bản \d+ · Bản tạm/ })
  await expect(provisionalHeading).toBeVisible()
  const provisionalText = await provisionalHeading.textContent()
  const provisionalRevision = Number(provisionalText?.match(/^Phiên bản (\d+) · Bản tạm$/)?.[1])
  expect(provisionalRevision).toBeGreaterThan(0)
  await expect(page.getByText("Kiểm soát chính thức không phát hiện yếu tố chặn.")).toBeVisible()

  await page.reload()
  await page.getByLabel("Ngày vận hành").fill(operatingDay)
  await expect(page.getByRole("heading", { name: `Phiên bản ${provisionalRevision} · Bản tạm` })).toBeVisible()
  await page.getByRole("button", { name: "Phát hành bản chính thức" }).click()
  const finalRevision = provisionalRevision + 1
  await expect(page.getByRole("heading", { name: `Phiên bản ${finalRevision} · Bản chính thức` })).toBeVisible()
  await expect(page.getByText("Sẵn sàng theo nguồn tại thời điểm chốt này.")).toBeVisible()

  const url = page.url()
  await page.close()
  const reopened = await context.newPage()
  await reopened.goto(url)
  await reopened.getByLabel("Ngày vận hành").fill(operatingDay)
  await expect(reopened.getByRole("heading", { name: `Phiên bản ${finalRevision} · Bản chính thức` })).toBeVisible()
  await expect(reopened.getByText(`Phiên bản ${provisionalRevision}`, { exact: true })).toBeVisible()
  await expect(reopened.getByText(`Phiên bản ${finalRevision}`, { exact: true })).toBeVisible()
})

test("operational workspaces fit phone, tablet, and desktop viewports", async ({ page }) => {
  const fixture = seedCatalogFixture()
  await signIn(page, fixture)
  await refreshPosAuthorization(page)

  const workspaces = [
    ["/dashboard", "Tổng quan ca vận hành"],
    ["/pos", "Bán hàng tại quầy"],
    ["/orders", "Đơn hàng và tài chính"],
    ["/kitchen", "Hàng đợi pha chế"],
    ["/service", "Bàn giao & in vận hành"],
    ["/availability", "Tạm hết món nhanh"],
    ["/cash", "Ca tiền mặt và quyền giữ ngăn kéo"],
    ["/daily-closing", "Đối soát ngày vận hành"],
  ] as const

  for (const viewport of [{ width: 390, height: 844 }, { width: 768, height: 1024 }, { width: 1440, height: 900 }]) {
    await page.setViewportSize(viewport)
    for (const [path, heading] of workspaces) {
      await page.goto(path)
      await expect(page.getByRole("heading", { name: heading })).toBeVisible()
      const dimensions = await page.evaluate(() => ({
        client: document.documentElement.clientWidth,
        scroll: document.documentElement.scrollWidth,
      }))
      expect(dimensions.scroll, `${path} overflows at ${viewport.width}px`).toBeLessThanOrEqual(dimensions.client + 1)
      const unnamedButtons = await page.locator("button:visible").evaluateAll((buttons) => buttons.filter((button) =>
        !button.getAttribute("aria-label") && !button.getAttribute("aria-labelledby") && !button.textContent?.trim()
      ).length)
      expect(unnamedButtons, `${path} has unnamed visible buttons`).toBe(0)
    }
  }
})

test("a connection failure preserves the create intent and blocks retry while its outcome is unknown", async ({ context, page }) => {
  const fixture = seedCatalogFixture()
  await signIn(page, fixture)
  await refreshPosAuthorization(page)
  await page.goto("/pos")
  await expect(page.getByRole("heading", { name: "Bán hàng tại quầy" })).toBeVisible()

  try {
    await context.setOffline(true)
    await page.getByRole("button", { name: "Tạo đơn nháp" }).click()
    await expect(page.getByText("Chưa xác định kết quả", { exact: true })).toBeVisible()
  } finally {
    await context.setOffline(false)
  }

  let retryRequests = 0
  page.on("request", (request) => {
    if (request.method() === "POST" && request.url().endsWith(`/api/v1/branches/${fixture.branch_id}/orders`)) {
      retryRequests += 1
    }
  })
  await page.getByRole("button", { name: "Tạo đơn nháp" }).click()
  await expect(page.getByText(
    "Kết quả thao tác trước chưa được đối chiếu; không thể gửi lại lệnh.",
    { exact: true },
  )).toBeVisible()
  await expect(page.getByText(/^Đơn AF-/)).toHaveCount(0)
  expect(retryRequests).toBe(0)
})

test("two open POS tabs reserve one unresolved command before either request is sent", async ({ context, page }) => {
  const fixture = seedCatalogFixture()
  await signIn(page, fixture)
  await refreshPosAuthorization(page)
  await page.goto("/pos")

  const secondPage = await context.newPage()
  const sessionEntries = await page.evaluate(() => Object.entries(sessionStorage))
  await secondPage.goto("/pos")
  await secondPage.evaluate((entries) => {
    entries.forEach(([key, value]) => sessionStorage.setItem(key, value))
  }, sessionEntries)
  await refreshPosAuthorization(secondPage)
  await secondPage.reload()

  let submittedCreates = 0
  let releaseRequest: (() => void) | undefined
  const holdRequest = new Promise<void>((resolve) => { releaseRequest = resolve })
  await context.route(new RegExp(`/api/v1/branches/${fixture.branch_id}/orders$`), async (route) => {
    if (route.request().method() !== "POST") return route.continue()
    submittedCreates += 1
    await holdRequest
    await route.abort("failed")
  })

  const firstClick = page.getByRole("button", { name: "Tạo đơn nháp" }).click()
  await expect(secondPage.getByRole("button", { name: "Đối chiếu lại" })).toBeVisible()
  const blockedClick = secondPage.getByRole("button", { name: "Tạo đơn nháp" }).click()

  await expect.poll(() => submittedCreates).toBe(1)
  releaseRequest?.()
  await Promise.all([firstClick, blockedClick])
})

test("a gateway timeout before request acceptance creates no Order and permits one clean retry", async ({ page }) => {
  const fixture = seedCatalogFixture()
  await signIn(page, fixture)
  await refreshPosAuthorization(page)
  await page.goto("/pos")
  await expect(page.getByRole("heading", { name: "Bán hàng tại quầy" })).toBeVisible()

  let rejectedBeforeAcceptance = true
  let submittedCreates = 0
  await page.route(new RegExp(`/api/v1/branches/${fixture.branch_id}/orders$`), async (route) => {
    if (route.request().method() !== "POST") return route.continue()
    submittedCreates += 1
    if (!rejectedBeforeAcceptance) return route.continue()
    rejectedBeforeAcceptance = false
    await route.fulfill({
      status: 504,
      contentType: "application/json",
      body: JSON.stringify({
        error: {
          code: "request_timeout_before_acceptance",
          message: "Request timed out before server acceptance.",
          retryable: true,
        },
      }),
    })
  })

  await page.getByRole("button", { name: "Tạo đơn nháp" }).click()
  await expect(page.getByText(messages.common.errors.internal_error)).toBeVisible()
  await page.goto("/orders")
  await expect(page.getByRole("button").filter({ hasText: /^AF-/ })).toHaveCount(0)

  await page.goto("/pos")
  await page.getByRole("button", { name: "Tạo đơn nháp" }).click()
  const orderTitle = page.getByText(/^Đơn AF-/)
  await expect(orderTitle).toBeVisible()
  const orderNumber = (await orderTitle.textContent())?.replace(/^Đơn /, "")
  if (!orderNumber) throw new Error("Order number was not rendered after a pre-acceptance timeout retry")

  await page.goto("/orders")
  await expect(page.getByRole("button").filter({ hasText: orderNumber })).toHaveCount(1)
  expect(submittedCreates).toBe(2)
})

test("a Draft and its deep links recover authoritative detail after reload", async ({ context, page }) => {
  const fixture = seedCatalogFixture()
  await signIn(page, fixture)
  await refreshPosAuthorization(page)
  const draft = await createDraftWithItem(page)

  await expect(page).toHaveURL(new RegExp(`[?&]order=${draft.orderId}(?:&|$)`))
  await page.reload()
  await expect(page.getByText("Paginated Product 001", { exact: false }).last()).toBeVisible()

  const draftUrl = page.url()
  await page.close()
  const reopened = await context.newPage()
  await reopened.goto(draftUrl)
  await expect(reopened.getByText("Paginated Product 001", { exact: false }).last()).toBeVisible()

  await reopened.goto(`/orders?order=${draft.orderId}`)
  await expect(reopened.getByRole("heading", { name: "Chi tiết đơn" })).toBeVisible()
  await expect(reopened.getByText("Paginated Product 001", { exact: false })).toBeVisible()
  await expect(reopened.getByRole("link", { name: "Tiếp tục trong POS" }))
    .toHaveAttribute("href", `/pos?order=${draft.orderId}`)
})

test("server-committed Order and Cash payment recover after lost responses and reload without duplicates", async ({ page }) => {
  test.setTimeout(180_000)
  const fixture = seedCatalogFixture()
  await signIn(page, fixture)
  await refreshPosAuthorization(page)
  await ensureCashSessionOpen(page)

  let reconciliationAvailable = false
  let submittedCreates = 0
  let submittedCashConfirmations = 0
  let committedOrderId: string | null = null
  let committedOrderNumber: string | null = null
  let committedPaymentAttemptId: string | null = null
  await page.route(/\/mobile-command-reconciliations$/, async (route) => {
    if (reconciliationAvailable) return route.continue()
    await route.abort("failed")
  })
  await page.route(new RegExp(`/api/v1/branches/${fixture.branch_id}/orders$`), async (route) => {
    if (route.request().method() !== "POST") return route.continue()
    submittedCreates += 1
    const accepted = await route.fetch()
    expect(accepted.status()).toBe(201)
    const data = readRecord(readRecord(await accepted.json()).data)
    committedOrderId = readString(data.id)
    committedOrderNumber = readString(readRecord(data.attributes).order_number)
    await route.abort("failed")
  })

  await page.goto("/pos")
  await page.getByRole("button", { name: "Tạo đơn nháp" }).click()
  await expect(page.getByRole("button", { name: "Đối chiếu lại" })).toBeVisible()
  await page.reload()
  await expect(page.getByRole("button", { name: "Đối chiếu lại" })).toBeVisible()
  reconciliationAvailable = true
  await page.getByRole("button", { name: "Đối chiếu lại" }).click()
  await expect(page.getByRole("button", { name: "Đối chiếu lại" })).toHaveCount(0)

  if (!committedOrderId || !committedOrderNumber) throw new Error("Committed Order evidence was not captured")
  expect(submittedCreates).toBe(1)
  expect(await countApiResources(page, `/api/v1/branches/${fixture.branch_id}/orders?page[limit]=50`, committedOrderId))
    .toBe(1)

  await addItemAndConfirmOrder(page, committedOrderId)
  await page.route(/\/payment-attempts\/cash-confirmations$/, async (route) => {
    if (route.request().method() !== "POST") return route.continue()
    submittedCashConfirmations += 1
    const accepted = await route.fetch()
    expect(accepted.status()).toBe(201)
    const data = readRecord(readRecord(await accepted.json()).data)
    committedPaymentAttemptId = readString(data.id)
    await route.abort("failed")
  })
  reconciliationAvailable = false
  await page.getByRole("button", { name: "Xác nhận đủ tiền mặt" }).click()
  await page.getByRole("alertdialog").getByRole("button", { name: "Xác nhận đã thu tiền" }).click()
  await expect(page.getByRole("button", { name: "Đối chiếu lại" })).toBeVisible()
  await page.reload()
  await expect(page.getByRole("button", { name: "Đối chiếu lại" })).toBeVisible()
  reconciliationAvailable = true
  await page.getByRole("button", { name: "Đối chiếu lại" }).click()
  await expect(page.getByRole("button", { name: "Đối chiếu lại" })).toHaveCount(0)

  if (!committedPaymentAttemptId) throw new Error("Committed payment evidence was not captured")
  expect(submittedCashConfirmations).toBe(1)
  expect(await countApiResources(
    page,
    `/api/v1/branches/${fixture.branch_id}/orders/${committedOrderId}/payment-activity?page[limit]=50`,
    committedPaymentAttemptId,
  )).toBe(1)
})

test("a committed Order with a malformed success response remains recoverable after reload", async ({ page }) => {
  const fixture = seedCatalogFixture()
  await signIn(page, fixture)
  await refreshPosAuthorization(page)

  let reconciliationAvailable = false
  let submittedCreates = 0
  let committedOrderId: string | null = null
  await page.route(/\/mobile-command-reconciliations$/, async (route) => {
    if (reconciliationAvailable) return route.continue()
    await route.abort("failed")
  })
  await page.route(new RegExp(`/api/v1/branches/${fixture.branch_id}/orders$`), async (route) => {
    if (route.request().method() !== "POST") return route.continue()
    submittedCreates += 1
    const accepted = await route.fetch()
    expect(accepted.status()).toBe(201)
    committedOrderId = readString(readRecord(readRecord(await accepted.json()).data).id)
    await route.fulfill({
      status: 201,
      contentType: "application/json",
      body: "{",
    })
  })

  await page.goto("/pos")
  await page.getByRole("button", { name: "Tạo đơn nháp" }).click()
  await expect(page.getByRole("button", { name: "Đối chiếu lại" })).toBeVisible()
  await page.reload()
  await expect(page.getByRole("button", { name: "Đối chiếu lại" })).toBeVisible()

  reconciliationAvailable = true
  await page.getByRole("button", { name: "Đối chiếu lại" }).click()
  await expect(page.getByRole("button", { name: "Đối chiếu lại" })).toHaveCount(0)

  if (!committedOrderId) throw new Error("Committed Order evidence was not captured")
  expect(submittedCreates).toBe(1)
  expect(await countApiResources(
    page,
    `/api/v1/branches/${fixture.branch_id}/orders?page[limit]=50`,
    committedOrderId,
  )).toBe(1)
})

test("two distinct Orders and payments complete consecutively in one Branch", async ({ page }) => {
  const fixture = seedCatalogFixture()
  await signIn(page, fixture)
  await refreshPosAuthorization(page)
  await ensureCashSessionOpen(page)

  const orderNumbers: string[] = []
  for (let index = 0; index < 2; index += 1) {
    const orderNumber = await createAndConfirmOrder(page)
    orderNumbers.push(orderNumber)
    await page.getByRole("button", { name: "Xác nhận đủ tiền mặt" }).click()
    await page.getByRole("alertdialog").getByRole("button", { name: "Xác nhận đã thu tiền" }).click()
    await expect(page.getByText("Thanh toán được xác nhận")).toBeVisible()
  }
  expect(orderNumbers[1]).not.toBe(orderNumbers[0])

  const evidence = await page.evaluate(async ({ branchId, expectedOrderNumbers }) => {
    const ordersResponse = await fetch(`/api/v1/branches/${branchId}/orders?page[limit]=50`)
    if (!ordersResponse.ok) throw new Error(`Order evidence read failed with ${ordersResponse.status}`)
    const ordersBody = await ordersResponse.json() as {
      data?: Array<{ id?: string, attributes?: { order_number?: string } }>
    }
    return Promise.all(expectedOrderNumbers.map(async (orderNumber) => {
      const matches = ordersBody.data?.filter((item) => item.attributes?.order_number === orderNumber) ?? []
      const orderId = matches[0]?.id
      if (!orderId) return { orderNumber, orderCount: matches.length, successfulPaymentCount: 0 }
      const activityResponse = await fetch(
        `/api/v1/branches/${branchId}/orders/${orderId}/payment-activity?page[limit]=50`,
      )
      if (!activityResponse.ok) {
        throw new Error(`Payment evidence read failed with ${activityResponse.status}`)
      }
      const activityBody = await activityResponse.json() as {
        data?: Array<{ type?: string, attributes?: { status?: string } }>
      }
      const successfulPaymentCount = activityBody.data?.filter((item) => (
        item.type === "payment_attempt" && item.attributes?.status === "succeeded"
      )).length ?? 0
      return { orderNumber, orderCount: matches.length, successfulPaymentCount }
    }))
  }, { branchId: fixture.branch_id, expectedOrderNumbers: orderNumbers })

  expect(evidence).toEqual(orderNumbers.map((orderNumber) => ({
    orderNumber,
    orderCount: 1,
    successfulPaymentCount: 1,
  })))
})

test("a timeout after Refund acceptance recovers status without duplicating the command", async ({ page }) => {
  const fixture = seedCatalogFixture()
  await signIn(page, fixture)
  await refreshPosAuthorization(page)
  await ensureCashSessionOpen(page)
  const orderNumber = await createAndConfirmOrder(page)
  await page.getByRole("button", { name: "Xác nhận đủ tiền mặt" }).click()
  await page.getByRole("alertdialog").getByRole("button", { name: "Xác nhận đã thu tiền" }).click()
  await expect(page.getByText("Thanh toán được xác nhận")).toBeVisible()
  await openOrder(page, orderNumber)

  let reconciliationAvailable = false
  let submittedRefunds = 0
  let committedRefundId: string | null = null
  await page.route(/\/mobile-command-reconciliations$/, async (route) => {
    if (reconciliationAvailable) return route.continue()
    await route.abort("failed")
  })
  await page.route(/\/api\/v1\/branches\/[^/]+\/orders\/[^/]+\/refunds$/, async (route) => {
    if (route.request().method() !== "POST") return route.continue()
    submittedRefunds += 1
    const accepted = await route.fetch()
    expect(accepted.status()).toBe(201)
    committedRefundId = readString(readRecord(readRecord(await accepted.json()).data).id)
    await route.abort("failed")
  })

  const refundCard = page.getByTestId("payment-refund-card")
  await refundCard.getByLabel("Số tiền hoàn theo đơn vị nhỏ nhất").fill("1000")
  await refundCard.getByRole("button", { name: "Yêu cầu hoàn tiền" }).click()

  await expect(page.getByText("Chưa xác định kết quả", { exact: true })).toBeVisible()
  await expect(refundCard.getByText("Đã yêu cầu", { exact: true })).toBeVisible()
  expect(submittedRefunds).toBe(1)

  await page.reload()
  const refundOutcome = page.getByRole("status").filter({ hasText: "Yêu cầu hoàn tiền" })
  await expect(refundOutcome.getByRole("button", { name: "Đối chiếu lại" })).toBeVisible()
  await expect(refundCard.getByText("Đã yêu cầu", { exact: true })).toBeVisible()
  reconciliationAvailable = true
  await refundOutcome.getByRole("button", { name: "Đối chiếu lại" }).click()
  await expect(refundOutcome.getByRole("button", { name: "Đối chiếu lại" })).toHaveCount(0)
  if (!committedRefundId) throw new Error("Committed Refund evidence was not captured")
  const recovery: unknown = await page.evaluate(async ({ branchId, targetOrderNumber }) => {
    const ordersResponse = await fetch(`/api/v1/branches/${branchId}/orders?page[limit]=50`)
    const ordersBody = await ordersResponse.json() as {
      data?: Array<{ id?: string, attributes?: { order_number?: string } }>
    }
    const orderId = ordersBody.data?.find((item) => item.attributes?.order_number === targetOrderNumber)?.id
    if (!orderId) throw new Error("Order was not found for Refund evidence verification")
    const response = await fetch(`/api/v1/branches/${branchId}/orders/${orderId}/payment-recovery`)
    if (!response.ok) throw new Error(`Refund recovery read failed with ${response.status}`)
    return response.json()
  }, { branchId: fixture.branch_id, targetOrderNumber: orderNumber })
  const refunds = readRecord(readRecord(readRecord(recovery).data).attributes).refunds
  expect(Array.isArray(refunds) ? refunds.filter((value) => (
    readRecord(value).id === committedRefundId
  )).length : -1).toBe(1)
  expect(submittedRefunds).toBe(1)
})

test("duplicate repricing replays consistently while a stale mutation is rejected", async ({ page }) => {
  const fixture = seedCatalogFixture()
  await signIn(page, fixture)
  await refreshPosAuthorization(page)
  const order = await createDraftWithItem(page)

  const result = await page.evaluate(async ({ branchId, orderId, itemId, version }) => {
    const csrf = sessionStorage.getItem("after-four.csrf-token")
    if (!csrf) throw new Error("CSRF evidence unavailable")
    const key = crypto.randomUUID()
    const headers = {
      Accept: "application/json",
      "Content-Type": "application/json",
      "Idempotency-Key": key,
      "If-Match": `"v${version}"`,
      "X-CSRF-Token": csrf,
    }
    const pricingPath = `/api/v1/branches/${branchId}/orders/${orderId}/pricing`
    const first = await fetch(pricingPath, { method: "POST", credentials: "include", headers, body: "{}" })
    const firstBody: unknown = await first.json()
    const replay = await fetch(pricingPath, { method: "POST", credentials: "include", headers, body: "{}" })
    const replayBody: unknown = await replay.json()
    const stale = await fetch(`/api/v1/branches/${branchId}/orders/${orderId}/items/${itemId}`, {
      method: "PATCH",
      credentials: "include",
      headers: { ...headers, "Idempotency-Key": crypto.randomUUID() },
      body: JSON.stringify({ data: { quantity: 2 } }),
    })
    const authoritative = await fetch(`/api/v1/branches/${branchId}/orders/${orderId}`, { credentials: "include" })
    const authoritativeBody: unknown = await authoritative.json()
    return {
      authoritativeBody,
      authoritativeStatus: authoritative.status,
      firstBody,
      firstStatus: first.status,
      replayBody,
      replayStatus: replay.status,
      staleStatus: stale.status,
    }
  }, { branchId: fixture.branch_id, ...order })

  expect(result.firstStatus).toBe(200)
  expect(result.replayStatus).toBe(200)
  expect(readRecord(result.replayBody).data).toEqual(readRecord(result.firstBody).data)
  expect(readRecord(readRecord(result.replayBody).meta).changed_item_ids)
    .toEqual(readRecord(readRecord(result.firstBody).meta).changed_item_ids)
  expect(result.staleStatus).toBe(409)
  expect(result.authoritativeStatus).toBe(200)
  expect(readOrderTotal(result.authoritativeBody)).toBe(readOrderTotal(result.firstBody))
})

test("POS renders loading, empty, and failed read states without inventing data", async ({ page }) => {
  const fixture = seedCatalogFixture()
  await signIn(page, fixture)
  await refreshPosAuthorization(page)
  let releaseMenu: (() => void) | null = null
  let firstMenu = true
  let failMenu = false
  const menuGate = new Promise<void>((resolve) => { releaseMenu = resolve })
  await page.route(`**/api/v1/branches/${fixture.branch_id}/menu?*`, async (route) => {
    if (firstMenu) {
      firstMenu = false
      await menuGate
    }
    if (failMenu) {
      await route.fulfill({
        status: 503,
        contentType: "application/json",
        body: JSON.stringify({ error: { code: "temporarily_unavailable", message: "Menu unavailable", retryable: true } }),
      })
      return
    }
    await route.fulfill({
      contentType: "application/json",
      body: JSON.stringify({
        data: { type: "branch_menu", id: fixture.branch_id, attributes: { branch_id: fixture.branch_id, items: [] } },
        meta: { page: { next_cursor: null, has_more: false } },
      }),
    })
  })

  await page.goto("/pos")
  await expect(page.getByText("Đang tải thực đơn đã công bố…")).toBeVisible()
  releaseMenu?.()
  await expect(page.getByText("Không có món phù hợp trong thực đơn Chi nhánh.")).toBeVisible()

  failMenu = true
  await page.reload()
  await expect(page.getByText(messages.common.errors.internal_error)).toBeVisible()
  await expect(page.getByText("Không có món phù hợp trong thực đơn Chi nhánh.")).toHaveCount(0)
})

test("Preparation polling preserves the loaded cursor window and selected later-page ticket", async ({ page }) => {
  test.setTimeout(90_000)
  const fixture = seedCatalogFixture()
  await signIn(page, fixture)
  await refreshPosAuthorization(page)
  let secondPageReads = 0

  await page.route(`**/api/v1/branches/${fixture.branch_id}/preparation-tickets**`, async (route) => {
    const url = new URL(route.request().url())
    const ticketMatch = url.pathname.match(/\/preparation-tickets\/([^/]+)$/)
    if (ticketMatch) {
      const ticketNumber = Number(ticketMatch[1].replace("ticket-", ""))
      await route.fulfill({
        contentType: "application/json",
        body: JSON.stringify({ data: preparationTicketResource(fixture.branch_id, ticketNumber, true) }),
      })
      return
    }
    const after = url.searchParams.get("page[after]")
    if (after) secondPageReads += 1
    const ticketNumbers = after ? [51] : Array.from({ length: 50 }, (_, index) => index + 1)
    await route.fulfill({
      contentType: "application/json",
      body: JSON.stringify({
        data: ticketNumbers.map((ticketNumber) => preparationTicketResource(fixture.branch_id, ticketNumber, false)),
        meta: { page: { next_cursor: after ? null : "cursor-50", has_more: !after } },
      }),
    })
  })

  await page.goto("/kitchen")
  await page.getByRole("button", { name: "Tải thêm phiếu" }).click()
  const laterTicket = page.getByRole("button").filter({ hasText: "AF-PAGE-051" })
  await expect(laterTicket).toBeVisible()
  await laterTicket.click()
  await expect(page.getByText("Phiếu ticket-51 · phiên bản 0")).toBeVisible()

  await expect.poll(() => secondPageReads, { timeout: 20_000 }).toBeGreaterThanOrEqual(2)
  await expect(laterTicket).toBeVisible()
  await expect(page.getByText("Phiếu ticket-51 · phiên bản 0")).toBeVisible()
})

async function createAndConfirmOrder(page: import("@playwright/test").Page) {
  await page.goto("/pos")
  await expect(page.getByRole("heading", { name: "Bán hàng tại quầy" })).toBeVisible()
  await page.getByRole("button", { name: "Tạo đơn nháp" }).click()
  const orderTitle = page.getByText(/^Đơn AF-/)
  await expect(orderTitle).toBeVisible()
  await page.getByLabel("Tìm món").fill("Paginated Product 001")
  const product = page.getByRole("button").filter({ hasText: "Paginated Product 001" })
  await expect(product).toBeEnabled()
  await product.click()
  const add = page.getByRole("button", { name: "Xác minh & thêm món" })
  await expect(add).toBeEnabled()
  await add.click()
  const orderNumber = (await orderTitle.textContent())?.replace(/^Đơn /, "")
  if (!orderNumber) throw new Error("Order number was not rendered")
  await page.getByRole("button", { name: "Định giá lại" }).click()
  await page.getByRole("button", { name: "Xác nhận đơn" }).click()
  await page.getByRole("alertdialog").getByRole("button", { name: "Xác nhận đơn" }).click()
  await expect(page.getByRole("button", { name: "Xác nhận đủ tiền mặt" })).toBeVisible()
  return orderNumber
}

async function ensureCashSessionOpen(page: import("@playwright/test").Page) {
  await page.goto("/cash")
  const open = page.getByRole("button", { name: "Mở ca" })
  const count = page.getByRole("button", { name: "Ghi kiểm đếm" })
  await expect(open.or(count)).toBeEnabled()
  if (!(await count.isVisible().catch(() => false))) await open.click()
  await expect(count).toBeVisible()
}

async function findUnusedDailyClosingDay(
  page: import("@playwright/test").Page,
  branchId: string,
) {
  return page.evaluate(async (targetBranchId) => {
    for (let offset = 2; offset <= 366; offset += 1) {
      const candidate = new Date(Date.now() - offset * 86_400_000).toISOString().slice(0, 10)
      const query = new URLSearchParams({ operating_day: candidate })
      const response = await fetch(`/api/v1/branches/${targetBranchId}/daily-closing?${query}`)
      if (!response.ok) throw new Error(`Daily Closing probe failed with ${response.status}`)

      const body = await response.json() as {
        data?: { attributes?: { history?: unknown[] } }
      }
      const history = body.data?.attributes?.history
      if (Array.isArray(history) && history.length === 0) return candidate
    }
    throw new Error("No unused Daily Closing operating day is available for browser acceptance")
  }, branchId)
}

async function ensureCashSessionClosed(page: import("@playwright/test").Page) {
  const open = page.getByRole("button", { name: "Mở ca" })
  const count = page.getByRole("button", { name: "Ghi kiểm đếm" })
  await expect(open.or(count)).toBeEnabled()
  if (!(await count.isVisible().catch(() => false))) return

  await page.getByLabel("Lý do / ghi chú bằng chứng").fill("Đặt lại ca tiền mặt Playwright bị gián đoạn")
  await page.getByRole("button", { name: "Đóng bắt buộc" }).click()
  await expect(page.getByText("Đóng bắt buộc đã được lưu.")).toBeVisible()
  await page.reload()
  await expect(page.getByText("Chưa mở", { exact: true })).toBeVisible()
}

async function switchUser(
  page: import("@playwright/test").Page,
  fixture: ReturnType<typeof seedCatalogFixture>,
  username: string,
) {
  await page.getByRole("button", { name: "Mở danh sách người dùng" }).click()
  await page.getByRole("menuitem", { name: "Đăng xuất" }).click()
  await signInAs(page, fixture, username)
  await refreshPosAuthorization(page)
  await page.reload()
}

async function createDraftWithItem(page: import("@playwright/test").Page) {
  await page.goto("/pos")
  await page.getByRole("button", { name: "Tạo đơn nháp" }).click()
  await expect(page.getByText(/^Đơn AF-/)).toBeVisible()
  await page.getByLabel("Tìm món").fill("Paginated Product 001")
  const product = page.getByRole("button").filter({ hasText: "Paginated Product 001" })
  await expect(product).toBeEnabled()
  await product.click()
  const responsePromise = page.waitForResponse((response) =>
    response.request().method() === "POST" && /\/orders\/[^/]+\/items$/.test(new URL(response.url()).pathname)
  )
  const add = page.getByRole("button", { name: "Xác minh & thêm món" })
  await expect(add).toBeEnabled()
  await add.click()
  const body: unknown = await (await responsePromise).json()
  const data = readRecord(readRecord(body).data)
  const attributes = readRecord(data.attributes)
  const items = attributes.items
  if (!Array.isArray(items) || items.length !== 1) throw new Error("Expected one order item")
  const version = data.version
  if (typeof version !== "number" || !Number.isInteger(version)) throw new Error("Expected an integer order version")
  return { orderId: readString(data.id), itemId: readString(readRecord(items[0]).id), version }
}

async function addItemAndConfirmOrder(
  page: import("@playwright/test").Page,
  orderId: string,
) {
  await page.goto(`/pos?order=${orderId}`)
  await expect(page.getByText(/^Đơn AF-/)).toBeVisible()
  await page.getByLabel("Tìm món").fill("Paginated Product 001")
  const product = page.getByRole("button").filter({ hasText: "Paginated Product 001" })
  await expect(product).toBeEnabled()
  await product.click()
  const add = page.getByRole("button", { name: "Xác minh & thêm món" })
  await expect(add).toBeEnabled()
  await add.click()
  await page.getByRole("button", { name: "Định giá lại" }).click()
  await page.getByRole("button", { name: "Xác nhận đơn" }).click()
  await page.getByRole("alertdialog").getByRole("button", { name: "Xác nhận đơn" }).click()
  await expect(page.getByRole("button", { name: "Xác nhận đủ tiền mặt" })).toBeVisible()
}

async function countApiResources(
  page: import("@playwright/test").Page,
  path: string,
  resourceId: string,
) {
  return page.evaluate(async ({ requestPath, targetId }) => {
    const response = await fetch(requestPath)
    if (!response.ok) throw new Error(`Evidence read failed with ${response.status}`)
    const body = await response.json() as { data?: Array<{ id?: string }> }
    return body.data?.filter((item) => item.id === targetId).length ?? -1
  }, { requestPath: path, targetId: resourceId })
}

function readOrderTotal(value: unknown) {
  const data = readRecord(readRecord(value).data)
  const total = readRecord(readRecord(data.attributes).total)
  return readString(total.amount)
}

function readRecord(value: unknown): Record<string, unknown> {
  if (!isRecord(value)) throw new Error("Expected an object")
  return value
}

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === "object" && value !== null && !Array.isArray(value)
}

function readString(value: unknown) {
  if (typeof value !== "string") throw new Error("Expected a string")
  return value
}

function preparationTicketResource(branchId: string, ticketNumber: number, detail: boolean) {
  const id = `ticket-${ticketNumber}`
  const attributes = {
    branch_id: branchId,
    order_id: `order-${ticketNumber}`,
    order_number: `AF-PAGE-${String(ticketNumber).padStart(3, "0")}`,
    service_channel: "takeaway",
    table_reference: null,
    status: "queued",
    version: 0,
    accepted_at: null,
    started_at: null,
    completed_at: null,
    created_at: "2026-12-06T00:00:00Z",
    updated_at: "2026-12-06T00:00:00Z",
    ...(detail ? { items: [{
      id: `item-${ticketNumber}`,
      product_name: "Cursor Coffee",
      variant_name: "Standard",
      modifiers: [],
      quantity: 1,
      note: null,
      status: "queued",
      started_at: null,
      completed_at: null,
    }] } : { item_count: 1, completed_item_count: 0 }),
  }
  return { type: "preparation_ticket", id, attributes }
}

async function openOrder(page: import("@playwright/test").Page, orderNumber: string) {
  await page.goto("/orders")
  await expect(page.getByRole("heading", { name: "Đơn hàng và tài chính" })).toBeVisible()
  await page.getByRole("button").filter({ hasText: orderNumber }).click()
  await expect(page.getByRole("heading", { name: "Thanh toán & quyết toán" })).toBeVisible()
}
