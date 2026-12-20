import { expect, test, type Route } from "@playwright/test"

const brandId = "10000000-0000-4000-8000-000000000001"
const ownerId = "20000000-0000-4000-8000-000000000001"
const branchA = "30000000-0000-4000-8000-000000000001"
const branchB = "30000000-0000-4000-8000-000000000002"

test("Owner selects any active Brand Branch and the POS reads only the server-selected Branch", async ({ page }) => {
  let selectedBranchId = branchA
  let workforceBranchReads = 0
  let ownerSelectionHeaders: Record<string, string> | null = null

  await page.addInitScript(() => {
    sessionStorage.setItem("after-four.owner-csrf-token", "owner-browser-csrf")
  })
  await page.route("**/api/v1/**", async (route) => {
    const request = route.request()
    const path = new URL(request.url()).pathname
    if (path === "/api/v1/auth/session-availability") return route.fulfill({ json: { kind: "owner" } })
    if (path === "/api/v1/auth/session" || path === "/api/v1/platform/root/session") return json(route, { error: { code: "authentication_required" } }, 401)
    if (path === "/api/v1/owner/session") return json(route, {
      session: { owner_identity_id: ownerId, brand_id: brandId, selected_branch_id: selectedBranchId },
    })
    if (path === "/api/v1/auth/session/branches") {
      workforceBranchReads += 1
      return json(route, { error: { code: "authentication_required" } }, 401)
    }
    if (path === "/api/v1/owner/session/branches") return json(route, ownerBranchContext(selectedBranchId))
    if (path === "/api/v1/owner/session/branch") {
      ownerSelectionHeaders = request.headers()
      selectedBranchId = (request.postDataJSON() as { branch_id: string }).branch_id
      return json(route, ownerBranchContext(selectedBranchId))
    }
    if (path === `/api/v1/branches/${branchA}/orders`) return json(route, orderPage(branchA, "AF-HANOI"))
    if (path === `/api/v1/branches/${branchB}/orders`) return json(route, orderPage(branchB, "AF-DANANG"))
    return json(route, { error: { code: "resource_not_found" } }, 404)
  })

  await page.goto("/orders")
  await expect(page.getByRole("heading", { name: "Đơn hàng và tài chính" })).toBeVisible()
  await expect(page.getByText("AF-HANOI", { exact: true })).toBeVisible()

  await page.getByRole("combobox", { name: "Chi nhánh vận hành" }).click()
  await page.getByRole("option", { name: "Đà Nẵng" }).click()

  await expect(page.getByText("AF-DANANG", { exact: true })).toBeVisible()
  await expect(page.getByText("AF-HANOI", { exact: true })).toHaveCount(0)
  expect(selectedBranchId).toBe(branchB)
  expect(ownerSelectionHeaders?.["x-owner-csrf-token"]).toBe("owner-browser-csrf")
  expect(ownerSelectionHeaders?.["if-match"]).toBe('"v0"')
  expect(workforceBranchReads).toBe(0)
})

test("Owner can switch the operational Branch from mobile navigation", async ({ page }) => {
  let selectedBranchId = branchA
  await page.setViewportSize({ width: 390, height: 844 })
  await page.addInitScript(() => {
    sessionStorage.setItem("after-four.owner-csrf-token", "owner-browser-csrf")
  })
  await page.route("**/api/v1/**", async (route) => {
    const path = new URL(route.request().url()).pathname
    if (path === "/api/v1/auth/session-availability") return route.fulfill({ json: { kind: "owner" } })
    if (path === "/api/v1/auth/session" || path === "/api/v1/platform/root/session") return json(route, { error: { code: "authentication_required" } }, 401)
    if (path === "/api/v1/owner/session") return json(route, {
      session: { owner_identity_id: ownerId, brand_id: brandId, selected_branch_id: selectedBranchId },
    })
    if (path === "/api/v1/auth/session/branches") return json(route, { error: { code: "authentication_required" } }, 401)
    if (path === "/api/v1/owner/session/branches") return json(route, ownerBranchContext(selectedBranchId))
    if (path === "/api/v1/owner/session/branch") {
      selectedBranchId = (route.request().postDataJSON() as { branch_id: string }).branch_id
      return json(route, ownerBranchContext(selectedBranchId))
    }
    if (path === `/api/v1/branches/${branchA}/orders`) return json(route, orderPage(branchA, "AF-HANOI"))
    if (path === `/api/v1/branches/${branchB}/orders`) return json(route, orderPage(branchB, "AF-DANANG"))
    return json(route, { error: { code: "resource_not_found" } }, 404)
  })

  await page.goto("/orders")
  await page.getByRole("button", { name: "Mở điều hướng" }).click()
  const mobileBranchSelect = page.getByRole("combobox", { name: "Chi nhánh vận hành" })
  await expect(mobileBranchSelect).toBeVisible()
  await mobileBranchSelect.click()
  await page.getByRole("option", { name: "Đà Nẵng" }).click()

  await expect(page.getByText("AF-DANANG", { exact: true })).toBeVisible()
  expect(selectedBranchId).toBe(branchB)
})

for (const outcome of ["success", "failure", "unknown"] as const) {
  test(`late ${outcome} response from the old Branch cannot restore its POS Order`, async ({ page }) => {
    let selectedBranchId = branchA
    let commandStarted = false
    let releaseCommand: (() => void) | undefined
    const commandGate = new Promise<void>((resolve) => { releaseCommand = resolve })
    await page.addInitScript(() => {
      sessionStorage.setItem("after-four.owner-csrf-token", "owner-browser-csrf")
    })
    await page.route("**/api/v1/**", async (route) => {
      const request = route.request()
      const url = new URL(request.url())
      const path = url.pathname
      if (path === "/api/v1/auth/session-availability") return route.fulfill({ json: { kind: "owner" } })
      if (path === "/api/v1/auth/session" || path === "/api/v1/platform/root/session") return json(route, { error: { code: "authentication_required" } }, 401)
      if (path === "/api/v1/owner/session") return json(route, {
        session: { owner_identity_id: ownerId, brand_id: brandId, selected_branch_id: selectedBranchId },
      })
      if (path === "/api/v1/auth/session/branches") return json(route, { error: { code: "authentication_required" } }, 401)
      if (path === "/api/v1/owner/session/branches") return json(route, ownerBranchContext(selectedBranchId))
      if (path === "/api/v1/owner/session/branch") {
        selectedBranchId = (request.postDataJSON() as { branch_id: string }).branch_id
        return json(route, ownerBranchContext(selectedBranchId))
      }
      if (path === `/api/v1/branches/${branchA}/menu` || path === `/api/v1/branches/${branchB}/menu`) {
        const branchId = path.includes(branchA) ? branchA : branchB
        return json(route, branchMenu(branchId))
      }
      if (path === `/api/v1/branches/${branchA}/orders` && request.method() === "POST") {
        commandStarted = true
        await commandGate
        if (outcome === "unknown") return route.abort("failed")
        if (outcome === "failure") {
          return json(route, { error: { code: "concurrent_modification", message: "Old Branch failure" } }, 409)
        }
        return json(route, draftOrder(branchA, "AF-OLD-BRANCH"), 201)
      }
      return json(route, { error: { code: "resource_not_found" } }, 404)
    })

    await page.goto("/pos")
    await expect(page.getByRole("combobox", { name: "Chi nhánh vận hành" })).toContainText("Hà Nội")
    await page.getByRole("button", { name: "Tạo đơn nháp" }).click()
    await expect.poll(() => commandStarted).toBe(true)

    await page.getByRole("combobox", { name: "Chi nhánh vận hành" }).click()
    await page.getByRole("option", { name: "Đà Nẵng" }).click()
    await expect(page.getByRole("combobox", { name: "Chi nhánh vận hành" })).toContainText("Đà Nẵng")
    releaseCommand?.()

    await expect(page.getByText("AF-OLD-BRANCH", { exact: true })).toHaveCount(0)
    await expect(page).not.toHaveURL(/\?order=/)
    await expect(page.getByRole("combobox", { name: "Chi nhánh vận hành" })).toContainText("Đà Nẵng")
    await expect(page.getByText("Old Branch failure", { exact: true })).toHaveCount(0)
    const expectedOutcome = outcome === "success"
      ? "Máy chủ đã ghi nhận thành công"
      : outcome === "failure"
        ? "Máy chủ đã từ chối thao tác"
        : "Chưa xác định kết quả; không gửi lại lệnh"
    await page.getByRole("button", { name: /Mở thông báo/ }).click()
    await expect(page.getByText(new RegExp(expectedOutcome))).toBeVisible()
    await expect(page.getByText(/Chi nhánh: Hà Nội/)).toBeVisible()
    if (outcome === "unknown") {
      await expect(page.getByRole("button", { name: "Đối chiếu lại" })).toHaveCount(0)
    }
  })
}

for (const reconciliationOutcome of ["committed", "failed", "unknown"] as const) {
  test(`reconciles a lost same-Branch response as ${reconciliationOutcome}`, async ({ page }) => {
    await page.addInitScript(() => {
      sessionStorage.setItem("after-four.owner-csrf-token", "owner-browser-csrf")
    })
    await page.route("**/api/v1/**", async (route) => {
      const request = route.request()
      const path = new URL(request.url()).pathname
      if (path === "/api/v1/auth/session-availability") return route.fulfill({ json: { kind: "owner" } })
      if (path === "/api/v1/auth/session" || path === "/api/v1/platform/root/session") return json(route, { error: { code: "authentication_required" } }, 401)
      if (path === "/api/v1/owner/session") return json(route, {
        session: { owner_identity_id: ownerId, brand_id: brandId, selected_branch_id: branchA },
      })
      if (path === "/api/v1/auth/session/branches") return json(route, { error: { code: "authentication_required" } }, 401)
      if (path === "/api/v1/owner/session/branches") return json(route, ownerBranchContext(branchA))
      if (path === `/api/v1/branches/${branchA}/menu`) return json(route, branchMenu(branchA))
      if (path === `/api/v1/branches/${branchA}/orders` && request.method() === "POST") {
        return route.abort("failed")
      }
      if (path === `/api/v1/branches/${branchA}/mobile-command-reconciliations`) {
        const body = request.postDataJSON() as {
          data: { commands: Array<{ intent_id: string }> }
        }
        const intentId = body.data.commands[0].intent_id
        const attributes = reconciliationOutcome === "unknown"
          ? { outcome: "unknown" }
          : {
              outcome: reconciliationOutcome,
              resource: { type: "order", id: "50000000-0000-4000-8000-000000000099", version: 0 },
              committed_at: "2026-12-17T08:00:00Z",
            }
        return json(route, {
          data: [{ type: "mobile_command_reconciliation", id: intentId, attributes }],
        })
      }
      return json(route, { error: { code: "resource_not_found" } }, 404)
    })

    await page.goto("/pos")
    await page.getByRole("button", { name: "Tạo đơn nháp" }).click()
    await page.getByRole("button", { name: /Mở thông báo/ }).click()

    if (reconciliationOutcome === "unknown") {
      await expect(page.getByText(/Kết quả vẫn chưa xác định/)).toBeVisible()
      await expect(page.getByRole("button", { name: "Đối chiếu lại" })).toBeVisible()
      await page.keyboard.press("Escape")
      await expect(page.getByRole("button", { name: "Tạo đơn nháp" })).toBeEnabled()
      await page.getByRole("button", { name: "Tạo đơn nháp" }).click()
      await expect(page.getByText(/Kết quả thao tác trước chưa được đối chiếu/)).toBeVisible()
    } else {
      await expect(page.getByText(/Đã đối chiếu với máy chủ/)).toBeVisible()
      await expect(page.getByText("50000000-0000-4000-8000-000000000099")).toHaveCount(0)
    }
  })
}

test("cancellation controls follow authoritative server eligibility and remain fail-closed when stale", async ({ page }) => {
  const orderId = "50000000-0000-4000-8000-000000000001"
  let blocker: "refund_required" | "financial_outcome_unknown" | "preparation_recovery_required" | null = "refund_required"
  await page.addInitScript(() => {
    sessionStorage.setItem("after-four.owner-csrf-token", "owner-browser-csrf")
  })
  await page.route("**/api/v1/**", async (route) => {
    const request = route.request()
    const path = new URL(request.url()).pathname
    if (path === "/api/v1/auth/session-availability") return route.fulfill({ json: { kind: "owner" } })
    if (path === "/api/v1/auth/session" || path === "/api/v1/platform/root/session") return json(route, { error: { code: "authentication_required" } }, 401)
    if (path === "/api/v1/owner/session") return json(route, {
      session: { owner_identity_id: ownerId, brand_id: brandId, selected_branch_id: branchA },
    })
    if (path === "/api/v1/auth/session/branches") return json(route, { error: { code: "authentication_required" } }, 401)
    if (path === "/api/v1/owner/session/branches") return json(route, ownerBranchContext(branchA))
    if (path === `/api/v1/branches/${branchA}/orders` && request.method() === "GET") {
      return json(route, orderPage(branchA, "AF-CANCEL-ELIGIBILITY"))
    }
    if (path === `/api/v1/branches/${branchA}/orders/${orderId}`) {
      return json(route, operationOrder(branchA, orderId, "AF-CANCEL-ELIGIBILITY"))
    }
    if (path === `/api/v1/branches/${branchA}/orders/${orderId}/cancellation`) {
      return json(route, {
        data: { cancellation_case: null, eligibility: { cancellable: blocker === null, blocker } },
      })
    }
    if (path === `/api/v1/branches/${branchA}/orders/${orderId}/cancellations`) {
      return json(route, {
        error: { code: "refund_required", message: "Đơn đã phát sinh thanh toán và cần quy trình hoàn tiền." },
      }, 409)
    }
    return json(route, { error: { code: "resource_not_found" } }, 404)
  })

  await page.goto(`/orders?order=${orderId}`)
  const recovery = page.getByTestId("operational-recovery-card")
  await expect(recovery.getByText("Đơn có khoản thanh toán cần hoàn tiền hoặc đối soát trước khi hủy.")).toBeVisible()
  await expect(recovery.getByRole("button", { name: "Hủy đơn" })).toHaveCount(0)

  blocker = "financial_outcome_unknown"
  await page.reload()
  await expect(recovery.getByText("Kết quả thanh toán chưa rõ; cần đối soát trước khi hủy.")).toBeVisible()
  await expect(recovery.getByRole("button", { name: "Hủy đơn" })).toHaveCount(0)

  blocker = "preparation_recovery_required"
  await page.reload()
  await expect(recovery.getByText("Đơn đã chuyển sang pha chế; cần quy trình khôi phục thay vì hủy trực tiếp.")).toBeVisible()
  await expect(recovery.getByRole("button", { name: "Hủy đơn" })).toHaveCount(0)

  blocker = null
  await page.reload()
  await expect(recovery.getByRole("button", { name: "Hủy đơn" })).toBeVisible()
  await recovery.getByLabel("Lý do vận hành").fill("Khách đổi ý")
  await recovery.getByRole("button", { name: "Hủy đơn" }).click()
  await expect(recovery.getByText("Đơn đã phát sinh thanh toán và cần quy trình hoàn tiền.")).toBeVisible()
})

function ownerBranchContext(selectedBranchId: string) {
  return {
    data: {
      type: "owner_branch_context",
      id: "40000000-0000-4000-8000-000000000001",
      attributes: {
        selected_branch_id: selectedBranchId,
        version: 0,
        role_key: "owner",
        capability_codes: ["pos.orders.read", "pos.orders.create"],
        branches: [
          { id: branchA, name: "Hà Nội", timezone_name: "Asia/Ho_Chi_Minh" },
          { id: branchB, name: "Đà Nẵng", timezone_name: "Asia/Ho_Chi_Minh" },
        ],
      },
    },
  }
}

function orderPage(branchId: string, orderNumber: string) {
  return {
    data: [{
      type: "order",
      id: `${branchId.slice(0, -1)}9`,
      attributes: {
        branch_id: branchId,
        order_number: orderNumber,
        channel: "takeaway",
        table_reference: null,
        status: "confirmed",
        total: { amount: "85000", currency: "VND" },
        created_at: "2026-12-17T08:00:00Z",
        updated_at: "2026-12-17T08:00:00Z",
      },
    }],
    meta: { page: { next_cursor: null, has_more: false } },
  }
}

function branchMenu(branchId: string) {
  return {
    data: {
      type: "branch_menu",
      id: branchId,
      attributes: { branch_id: branchId, items: [] },
    },
    meta: { page: { next_cursor: null, has_more: false } },
  }
}

function draftOrder(branchId: string, orderNumber: string) {
  return {
    data: {
      type: "order",
      id: `${branchId.slice(0, -1)}8`,
      version: 0,
      attributes: {
        branch_id: branchId,
        order_number: orderNumber,
        channel: "takeaway",
        table_reference: null,
        status: "draft",
        total: { amount: "0", currency: "VND" },
        gross_total: { amount: "0", currency: "VND" },
        loyalty_redemption: { amount: "0", currency: "VND" },
        customer_id: null,
        items: [],
        confirmed_at: null,
        payment_expires_at: null,
        created_at: "2026-12-17T08:00:00Z",
        updated_at: "2026-12-17T08:00:00Z",
      },
    },
  }
}

function operationOrder(branchId: string, orderId: string, orderNumber: string) {
  const representation = draftOrder(branchId, orderNumber)
  representation.data.id = orderId
  representation.data.attributes.status = "confirmed"
  representation.data.attributes.total = { amount: "85000", currency: "VND" }
  representation.data.attributes.gross_total = { amount: "85000", currency: "VND" }
  return representation
}

async function json(route: Route, body: unknown, status = 200) {
  await route.fulfill({ status, contentType: "application/json", body: JSON.stringify(body) })
}
