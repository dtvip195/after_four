import { expect, test, type Route } from "@playwright/test"
import { messages } from "@after-four/contracts"

const branchId = "11111111-1111-4111-8111-111111111111"
const variantId = "22222222-2222-4222-8222-222222222222"
const ticketId = "33333333-3333-4333-8333-333333333333"
const handoffId = "44444444-4444-4444-8444-444444444444"
const orderId = "55555555-5555-4555-8555-555555555555"
const printJobId = "66666666-6666-4666-8666-666666666666"
const brandId = "77777777-7777-4777-8777-777777777777"
const membershipId = "88888888-8888-4888-8888-888888888888"
const effectiveCapabilities = [
  "pos.catalog.availability.manage",
  "pos.catalog.availability.read",
  "pos.preparation.handoff.read",
]

test.beforeEach(async ({ page }) => {
  await page.addInitScript(() => {
    sessionStorage.setItem("after-four.csrf-token", "stage-c-browser-csrf")
    window.print = () => undefined
  })
  await page.route("**/api/v1/auth/session-availability", (route) => json(route, { kind: "workforce" }))
  await page.route("**/api/v1/auth/session", (route) => json(route, {
    session: {
      user_id: "user-stage-c",
      brand_id: brandId,
      branch_id: branchId,
      workforce_branch_membership_id: membershipId,
      role_key: "manager",
      effective_capabilities: effectiveCapabilities,
    },
  }))
  await page.route("**/api/v1/auth/session/branches", (route) => json(route, {
    memberships: [{
      id: membershipId,
      brand_id: brandId,
      brand_name: "After four",
      branch_id: branchId,
      branch_name: "Hai Bà Trưng",
      branch_timezone_name: "Asia/Ho_Chi_Minh",
      permission_profile_name: "Stage C test profile",
      permission_profile_version: 1,
      role_key: "manager",
      capability_codes: effectiveCapabilities,
    }],
    selected_membership_id: membershipId,
    version: 0,
  }))
  await page.route("**/api/v1/owner/session", (route) => json(route, {
    error: { code: "unauthorized", message: "Unauthorized" },
  }, 401))
  await page.route("**/api/v1/platform/root/session", (route) => json(route, {
    error: { code: "unauthorized", message: "Unauthorized" },
  }, 401))
  await page.route(`**/api/v1/branches/${branchId}/orders**`, (route) => json(route, {
    data: [],
    meta: { page: { next_cursor: null, has_more: false } },
  }))
  await page.route("**/api/v1/pos/catalog-contexts", (route) => json(route, {
    data: {
      type: "pos_catalog_context_directory",
      id: brandId,
      attributes: {
        brand_name: "After four",
        brands: [{
          id: brandId,
          name: "After four",
          branches: [{ id: branchId, name: "Hai Bà Trưng", timezone_name: "Asia/Ho_Chi_Minh" }],
        }],
      },
    },
  }))
})

test("frontline handoff and print evidence remain explicit across reload and browser printing", async ({ page }) => {
  let handedOver = false
  let printStatus = "requested"
  await page.route(`**/api/v1/branches/${branchId}/preparation-handoffs`, (route) => json(route, {
    data: handedOver ? [handoff("preparing", null), handoff("handed_over", 1)] : [handoff("preparing", null), handoff("ready", 0)],
  }))
  await page.route(`**/api/v1/branches/${branchId}/print-jobs`, async (route) => {
    if (route.request().method() === "GET") return json(route, { data: [] })
    return json(route, { data: printJob(printStatus, printStatus === "requested" ? 0 : 1) }, 201)
  })
  await page.route(`**/api/v1/branches/${branchId}/preparation-handoffs/${handoffId}/completions`, (route) => {
    handedOver = true
    return json(route, { data: handoff("handed_over", 1) })
  })
  await page.route(`**/api/v1/branches/${branchId}/print-jobs/${printJobId}/submissions`, (route) => {
    printStatus = "submitted_to_browser"
    return json(route, { data: printJob(printStatus, 1) })
  })

  await page.goto("/service?source_kind=preparation_ticket")
  await expect(page.getByRole("heading", { name: "Bàn giao và in vận hành" })).toBeVisible()
  await expect(page.getByText("Đang pha 0/1")).toBeVisible()
  await expect(page.getByText("Chờ nhận >10 phút", { exact: true })).toBeVisible()
  await expect(page.getByText("Bàn B07", { exact: false })).toHaveCount(2)
  await expect(page.getByText("Đường: Ít", { exact: false }).first()).toBeVisible()

  await page.getByRole("button", { name: "Khớp mã đơn & đã nhận" }).click()
  await expect(page.getByRole("button", { name: "Khớp mã đơn & đã nhận" })).toHaveCount(0)
  await page.reload()
  await expect(page.getByRole("button", { name: "Khớp mã đơn & đã nhận" })).toHaveCount(0)
  await expect(page.getByText("Đang pha 0/1")).toBeVisible()

  await page.getByLabel("Chọn phiếu pha chế").click()
  await page.getByRole("option", { name: /AF-000041/ }).click()
  await page.getByRole("button", { name: "Tạo bản xem trước" }).click()
  await expect(page.getByText("PHIẾU PHA CHẾ", { exact: true })).toBeVisible()
  await expect(page.locator(".print-document").getByText("Đường: Ít", { exact: false })).toBeVisible()
  await page.getByRole("button", { name: "Mở hộp thoại in" }).click()
  await expect(page.getByText("Đang chờ nhân viên xác nhận kết quả vật lý.")).toBeVisible()
  await expect(page.getByText("Mở hộp thoại không đồng nghĩa đã in ra giấy.")).toBeVisible()
})

test("stockout UI exposes loading, stale, unknown, permission and recovery states", async ({ page }) => {
  let releaseRead: (() => void) | undefined
  const readGate = new Promise<void>((resolve) => { releaseRead = resolve })
  let commandAttempt = 0
  await page.route(`**/api/v1/branches/${branchId}/catalog/availability`, async (route) => {
    await readGate
    return json(route, { data: [availability(true, 0)] })
  })
  await page.route(`**/api/v1/branches/${branchId}/catalog/variants/${variantId}/availability-changes`, async (route) => {
    commandAttempt += 1
    if (commandAttempt === 1) return json(route, {
      error: { code: "concurrent_modification", message: "Trạng thái bán hàng đã thay đổi. Hãy tải lại." },
    }, 409)
    await route.abort("failed")
  })

  await page.goto("/availability")
  await expect(page.getByText("Đang tải trạng thái khả dụng chính thức của Chi nhánh…")).toBeVisible()
  releaseRead?.()
  await expect(page.getByText("Paginated Product 001")).toBeVisible()
  await page.getByRole("button", { name: /Paginated Product 001/ }).click()
  await page.getByLabel("Lý do bắt buộc").fill("Hết hạt rang trong ca")
  await page.getByRole("button", { name: "Đánh dấu tạm hết" }).click()
  await expect(page.getByText("Trạng thái bán hàng đã thay đổi. Hãy tải lại.")).toBeVisible()
  await page.getByRole("button", { name: "Đánh dấu tạm hết" }).click()
  await expect(page.getByText("Chưa xác định kết quả", { exact: true })).toBeVisible()

  await page.unroute(`**/api/v1/branches/${branchId}/catalog/availability`)
  await page.route(`**/api/v1/branches/${branchId}/catalog/availability`, (route) => json(route, {
    error: { code: "forbidden", message: "Forbidden" },
  }, 403))
  await page.reload()
  await expect(page.getByText("Máy chủ từ chối quyền")).toBeVisible()
})

test("frontline invalid reasons and print identifiers stay local and visible", async ({ page }) => {
  let mutations = 0
  await page.route(`**/api/v1/branches/${branchId}/preparation-handoffs`, (route) => json(route, { data: [handoff("ready", 0)] }))
  await page.route(`**/api/v1/branches/${branchId}/print-jobs`, async (route) => {
    if (route.request().method() !== "GET") mutations += 1
    return json(route, { data: [] })
  })
  await page.route(`**/api/v1/branches/${branchId}/catalog/availability`, (route) => json(route, { data: [availability(true, 0)] }))
  await page.route(`**/api/v1/branches/${branchId}/catalog/variants/${variantId}/availability-changes`, (route) => {
    mutations += 1
    return json(route, { data: availability(false, 1) })
  })

  await page.goto("/service")
  const preview = page.getByRole("button", { name: "Tạo bản xem trước" })
  await expect(preview).toBeEnabled()
  await preview.click()
  await expect(page.getByRole("alert").first()).toContainText(messages.preparation.errors.print_source_required)
  await expect(page.getByLabel("Chọn đơn hàng")).toBeVisible()

  await page.goto("/availability")
  await page.getByRole("button", { name: /Paginated Product 001/ }).click()
  const stockout = page.getByRole("button", { name: "Đánh dấu tạm hết" })
  await expect(stockout).toBeEnabled()
  await stockout.click()
  await expect(page.locator("#stockout-reason-error")).toHaveText(messages.common.errors.reason_required)
  expect(mutations).toBe(0)
})

test("Stage C workspaces fit phone, tablet and desktop with named, touch-sized actions", async ({ page }) => {
  await page.route(`**/api/v1/branches/${branchId}/preparation-handoffs`, (route) => json(route, {
    data: [handoff("ready", 0)],
  }))
  await page.route(`**/api/v1/branches/${branchId}/print-jobs`, (route) => json(route, { data: [] }))
  await page.route(`**/api/v1/branches/${branchId}/catalog/availability`, (route) => json(route, {
    data: [availability(true, 0)],
  }))

  for (const viewport of [{ width: 390, height: 844 }, { width: 768, height: 1024 }, { width: 1440, height: 900 }]) {
    await page.setViewportSize(viewport)
    for (const [path, heading] of [["/service", "Bàn giao và in vận hành"], ["/availability", "Tạm hết món nhanh"]] as const) {
      await page.goto(path)
      await expect(page.getByRole("heading", { name: heading })).toBeVisible()
      const result = await page.evaluate(() => ({
        clientWidth: document.documentElement.clientWidth,
        scrollWidth: document.documentElement.scrollWidth,
        unnamedButtons: [...document.querySelectorAll("button")].filter((button) => {
          const visible = button.getClientRects().length > 0
          return visible && !button.getAttribute("aria-label") &&
            !button.getAttribute("aria-labelledby") && !button.textContent?.trim()
        }).length,
        undersizedActions: [...document.querySelectorAll("button.min-h-target")].filter((button) => {
          const visible = button.getClientRects().length > 0
          return visible && button.getBoundingClientRect().height < 44
        }).length,
      }))
      expect(result.scrollWidth, `${path} overflows at ${viewport.width}px`).toBeLessThanOrEqual(result.clientWidth + 1)
      expect(result.unnamedButtons, `${path} has unnamed controls`).toBe(0)
      expect(result.undersizedActions, `${path} has undersized primary controls`).toBe(0)
      await page.keyboard.press("Tab")
      await expect(page.locator(":focus")).toBeVisible()
    }
  }
})

function handoff(status: "preparing" | "ready" | "handed_over", version: number | null) {
  return {
    type: "preparation_handoff",
    id: status === "preparing" ? "99999999-9999-4999-8999-999999999999" : handoffId,
    ...(version === null ? {} : { version }),
    attributes: {
      branch_id: branchId,
      ticket_id: status === "preparing" ? "77777777-7777-4777-8777-777777777777" : ticketId,
      order_id: status === "preparing" ? "88888888-8888-4888-8888-888888888888" : orderId,
      order_number: status === "preparing" ? "AF-000042" : "AF-000041",
      service_channel: "dine_in",
      table_reference: "Bàn B07",
      status,
      unclaimed: status === "ready",
      ready_at: status === "preparing" ? null : "2026-12-13T08:00:00Z",
      handed_over_at: status === "handed_over" ? "2026-12-13T08:02:00Z" : null,
      linkage_basis: status === "handed_over" ? "order_reference" : null,
      confirmation_method: status === "handed_over" ? "verbal_order_match" : null,
      issue_count: 0,
      latest_issue_reason: null,
      item_count: 1,
      completed_item_count: status === "preparing" ? 0 : 1,
      items: [{
        product_name: "Cà phê sữa",
        variant_name: "Đá",
        modifiers: [{ group_name: "Đường", option_name: "Ít" }],
        quantity: 1,
        note: "Ít ngọt",
        status: status === "preparing" ? "queued" : "completed",
      }],
    },
  }
}

function availability(available: boolean, version: number) {
  return {
    type: "branch_availability",
    id: variantId,
    version,
    attributes: {
      branch_id: branchId,
      product_name: "Paginated Product 001",
      variant_name: "Standard",
      available,
      reason: available ? null : "Hết hạt rang trong ca",
      expected_restored_at: null,
      changed_at: available ? null : "2026-12-13T08:00:00Z",
    },
  }
}

function printJob(status: string, version: number) {
  return {
    type: "print_job",
    id: printJobId,
    version,
    attributes: {
      branch_id: branchId,
      original_print_job_id: null,
      source_kind: "preparation_ticket",
      source_id: ticketId,
      source_number: "AF-000041",
      intended_destination: "preparation_bar",
      document: {
        document_type: "preparation_ticket",
        order_number: "AF-000041",
        table_reference: "Bàn B07",
        items: [{
          name: "Cà phê sữa · Đá",
          quantity: 1,
          modifiers: [{ group_name: "Đường", option_name: "Ít" }],
          note: "Ít ngọt",
        }],
      },
      document_fingerprint: "a".repeat(64),
      reprint_reason: null,
      status,
      latest_reason: null,
      requested_at: "2026-12-13T08:00:00Z",
      submitted_at: status === "submitted_to_browser" ? "2026-12-13T08:01:00Z" : null,
      completed_at: null,
    },
  }
}

async function json(route: Route, body: unknown, status = 200) {
  await route.fulfill({ status, contentType: "application/json", body: JSON.stringify(body) })
}
