import { expect, test } from "@playwright/test"

import {
  drainPreparationDispatches,
  grantPosAssurances,
  seedCatalogFixture,
  signIn,
  signInAs,
} from "./catalog-test-support"

test("Owner completes cash settlement, Preparation execution, refund, and bank reconciliation", async ({ page }) => {
  test.setTimeout(180_000)
  const fixture = seedCatalogFixture()
  await signIn(page, fixture)
  grantPosAssurances(fixture.username)

  const cashOrderNumber = await createAndConfirmOrder(page)
  await page.getByRole("button", { name: "Xác nhận đủ tiền mặt" }).click()
  await expect(page.getByText("Thanh toán được xác nhận")).toBeVisible()

  drainPreparationDispatches(cashOrderNumber)
  await page.goto("/kitchen")
  await expect(page.getByRole("heading", { name: "Hàng đợi pha chế" })).toBeVisible()
  await page.getByRole("button").filter({ hasText: cashOrderNumber }).click()
  await page.getByRole("button", { name: "Bắt đầu" }).click()
  await page.getByRole("button", { name: "Hoàn tất món" }).click()
  await page.getByRole("button", { name: "Hoàn tất ticket" }).click()
  await expect(page.getByText("completed", { exact: true }).last()).toBeVisible()

  await openOrder(page, cashOrderNumber)
  const refundCard = page.locator('[data-slot="card"]').filter({ hasText: "Refund" })
  await refundCard.getByLabel("Số tiền hoàn minor units").fill("1000")
  await refundCard.getByRole("button", { name: "Yêu cầu hoàn tiền" }).click()
  await expect(refundCard.getByText(/Refund .*requested/)).toBeVisible()
  await refundCard.getByRole("button", { name: "Phê duyệt" }).click()
  await page.getByLabel("Evidence digest (SHA-256 hex)").fill("a".repeat(64))
  await refundCard.getByRole("button", { name: "Thực thi" }).click()
  await expect(refundCard.getByText(/succeeded/)).toBeVisible()
  await expect(page.getByText("payment_refund_execution", { exact: true }).first()).toBeVisible()

  const bankOrderNumber = await createAndConfirmOrder(page)
  await openOrder(page, bankOrderNumber)
  await page.getByLabel("Nguồn").click()
  await page.getByRole("option", { name: "Quan sát ngân hàng" }).click()
  await page.getByLabel("Tham chiếu ngoài").fill(`BANK-${Date.now()}`)
  await page.getByLabel("Evidence digest (SHA-256 hex)").fill("b".repeat(64))
  await page.getByRole("button", { name: "Ghi nhận bằng chứng" }).click()
  const reconciliationCard = page.locator('[data-slot="card"]').filter({ hasText: "Reconciliation" })
  await expect(reconciliationCard.getByText(/Case/)).toBeVisible()
  await reconciliationCard.getByRole("button", { name: "Phê duyệt" }).click()
  await expect(page.getByText("fully_paid", { exact: true }).first()).toBeVisible()
  await expect(page.getByText("payment_reconciliation_decision", { exact: true }).first()).toBeVisible()
})

test("Branch Staff cannot elevate into owner financial authority", async ({ page }) => {
  const fixture = seedCatalogFixture()
  await signIn(page, fixture)
  grantPosAssurances(fixture.username)
  const orderNumber = await createAndConfirmOrder(page)

  await page.getByRole("button", { name: "Mở menu người dùng" }).click()
  await page.getByRole("menuitem", { name: "Đăng xuất" }).click()

  await signInAs(page, fixture, fixture.staff_username)
  grantPosAssurances(fixture.staff_username)
  await page.reload()
  await openOrder(page, orderNumber)
  const refundCard = page.locator('[data-slot="card"]').filter({ hasText: "Refund" })
  await refundCard.getByLabel("Số tiền hoàn minor units").fill("1000")
  await refundCard.getByRole("button", { name: "Yêu cầu hoàn tiền" }).click()
  await expect(page.getByText("Máy chủ từ chối quyền")).toBeVisible()

  const otherBranchStatus = await page.evaluate(async (branchId) => {
    const response = await fetch(`/api/v1/branches/${branchId}/orders?page[limit]=30`)
    return response.status
  }, fixture.other_branch_id)
  expect(otherBranchStatus).toBe(404)
})

test("operational workspaces fit tablet and desktop viewports", async ({ page }) => {
  const fixture = seedCatalogFixture()
  await signIn(page, fixture)
  grantPosAssurances(fixture.username)

  const workspaces = [
    ["/dashboard", "Tổng quan ca vận hành"],
    ["/pos", "Bán hàng tại quầy"],
    ["/orders", "Đơn hàng & tài chính"],
    ["/kitchen", "Hàng đợi pha chế"],
  ] as const

  for (const viewport of [{ width: 768, height: 1024 }, { width: 1440, height: 900 }]) {
    await page.setViewportSize(viewport)
    for (const [path, heading] of workspaces) {
      await page.goto(path)
      await expect(page.getByRole("heading", { name: heading })).toBeVisible()
      const dimensions = await page.evaluate(() => ({
        client: document.documentElement.clientWidth,
        scroll: document.documentElement.scrollWidth,
      }))
      expect(dimensions.scroll, `${path} overflows at ${viewport.width}px`).toBeLessThanOrEqual(dimensions.client + 1)
    }
  }
})

async function createAndConfirmOrder(page: import("@playwright/test").Page) {
  await page.goto("/pos")
  await expect(page.getByRole("heading", { name: "Bán hàng tại quầy" })).toBeVisible()
  await page.getByRole("button", { name: "Tạo đơn nháp" }).click()
  await page.getByLabel("Tìm món").fill("Paginated Product 001")
  await page.getByRole("button").filter({ hasText: "Paginated Product 001" }).click()
  await page.getByRole("button", { name: "Xác minh & thêm món" }).click()
  const orderTitle = page.getByText(/^Đơn AF-/)
  await expect(orderTitle).toBeVisible()
  const orderNumber = (await orderTitle.textContent())?.replace(/^Đơn /, "")
  if (!orderNumber) throw new Error("Order number was not rendered")
  await page.getByRole("button", { name: "Định giá lại" }).click()
  await page.getByRole("button", { name: "Xác nhận đơn" }).click()
  return orderNumber
}

async function openOrder(page: import("@playwright/test").Page, orderNumber: string) {
  await page.goto("/orders")
  await expect(page.getByRole("heading", { name: "Đơn hàng & tài chính" })).toBeVisible()
  await page.getByRole("button").filter({ hasText: orderNumber }).click()
  await expect(page.getByRole("heading", { name: "Payment & settlement" })).toBeVisible()
}
