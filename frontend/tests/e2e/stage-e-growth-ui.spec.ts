import { expect, test, type Page, type Route } from "@playwright/test"
import { messages } from "@after-four/contracts"

const branchId = "11111111-1111-4111-8111-111111111111"
const secondBranchId = "22222222-2222-4222-8222-222222222222"
const customerId = "33333333-3333-4333-8333-333333333333"
const ownerId = "44444444-4444-4444-8444-444444444444"
const brandId = "55555555-5555-4555-8555-555555555555"
const membershipId = "77777777-7777-4777-8777-777777777777"
const effectiveCapabilities = ["pos.customers.read"]

test("Customer workspace preserves guest checkout, scoped phone lookup, consent and history", async ({ page }) => {
  await mockOwnerSession(page)
  await page.route(`**/api/v1/branches/${branchId}/customers?q=*`, (route) => json(route, {
    data: [{
      id: customerId, display_name: "Khách thử nghiệm", phone: "0901234567", phone_masked: "•••• 4567",
      lifecycle_status: "active", contact_verification_state: "unverified",
      preferred_language: "vi", version: 0,
    }],
  }))
  await page.route(`**/api/v1/branches/${branchId}/customers/${customerId}`, (route) => json(route, {
    data: customerProfile(),
  }))
  await page.route(`**/api/v1/branches/${branchId}/customers/${customerId}/purchase-history`, (route) => json(route, {
    data: [{
      id: "66666666-6666-4666-8666-666666666666", branch_id: branchId,
      order_number: "AF-000042", status: "completed", gross_total_amount: 125000,
      loyalty_redemption_amount: 10000, paid_amount: 115000, refunded_amount: 0, revenue_amount: 115000,
      currency_code: "VND", created_at: "2026-12-14T01:00:00Z",
    }],
  }))

  await page.goto("/owner/customers")
  await expect(page.getByRole("heading", { name: "Hồ sơ khách hàng và thân thiết" })).toBeVisible()
  await expect(page.getByText("Khách hàng khác người dùng và nhân viên", { exact: false })).toBeVisible()
  await page.getByLabel("Số điện thoại khách hàng").fill("0901234567")
  await page.getByRole("button", { name: "Tìm", exact: true }).click()
  await expect(page.getByText("0901234567", { exact: true }).first()).toBeVisible()
  await page.getByRole("button", { name: /Khách thử nghiệm/ }).click()
  await expect(page.getByText("12", { exact: true }).first()).toBeVisible()
  await expect(page.getByText("Tiếp thị qua email: Đã rút lại")).toBeVisible()
  await expect(page.getByText("AF-000042")).toBeVisible()
  await expect(page.getByText("115.000 ₫")).toBeVisible()
  await expect(page.getByText("Lịch sử đồng thuận")).toBeVisible()
  await expect(page.getByText("Lịch sử mua hàng theo phạm vi")).toBeVisible()
})

test("Customer search and registration reject local errors without API traffic", async ({ page }) => {
  await mockOwnerSession(page)
  let requests = 0
  await page.route(`**/api/v1/branches/${branchId}/customers*`, (route) => {
    requests += 1
    return json(route, { data: [] })
  })
  await page.goto("/owner/customers")

  const search = page.getByRole("button", { name: "Tìm", exact: true })
  await expect(search).toBeEnabled()
  await search.click()
  await expect(page.getByRole("alert")).toContainText(messages.customers.errors.customer_search_required)
  await page.getByLabel("Số điện thoại khách hàng").fill("123")
  await search.click()
  await expect(page.getByRole("alert")).toContainText(messages.customers.errors.customer_search_invalid)
  await page.getByLabel("Số điện thoại khách hàng").fill(customerId)
  await search.click()
  await expect(page.getByRole("alert")).toContainText(messages.customers.errors.customer_search_invalid)

  const create = page.getByRole("button", { name: "Tạo hồ sơ" })
  await expect(create).toBeEnabled()
  await page.getByLabel("Email (tùy chọn)").fill("invalid")
  await create.click()
  const registrationAlert = page.getByRole("alert").filter({ hasText: messages.customers.errors.customer_name_required })
  await expect(registrationAlert).toContainText(messages.customers.errors.customer_name_required)
  await expect(registrationAlert).toContainText(messages.customers.errors.customer_phone_required)
  await expect(registrationAlert).toContainText(messages.customers.errors.customer_email_invalid)
  expect(requests).toBe(0)
})

test("Owner growth view exposes fail-closed onboarding, named provider status and two-Branch attribution", async ({ page }) => {
  await mockOwnerSession(page)
  await page.goto("/owner/growth")

  await expect(page.getByRole("heading", { name: "Tăng trưởng và mức độ hoàn thiện nền tảng", exact: true })).toBeVisible()
  await expect(page.getByText("Đã phân công quản lý")).toBeVisible()
  await expect(page.getByRole("button", { name: "Kích hoạt" })).toBeDisabled()
  await expect(page.getByText("Email giao dịch")).toBeVisible()
  await expect(page.getByText("Cần cấu hình").first()).toBeVisible()
  await expect(page.getByText("SMS tiếp thị khách hàng")).toBeVisible()
  await expect(page.getByText("Hai Bà Trưng").last()).toBeVisible()
  await expect(page.getByText("Cửa Đại").last()).toBeVisible()
  await expect(page.getByText("200.000 ₫", { exact: true })).toBeVisible()
  await expect(page.getByText("90.000 ₫", { exact: true })).toBeVisible()
})

test("Stage E workspaces remain keyboard reachable without horizontal overflow", async ({ page }) => {
  await mockOwnerSession(page)
  for (const viewport of [{ width: 390, height: 844 }, { width: 768, height: 1024 }, { width: 1440, height: 900 }]) {
    await page.setViewportSize(viewport)
    await page.goto("/owner/customers")
    await expect(page.getByRole("heading", { name: "Hồ sơ khách hàng và thân thiết" })).toBeVisible()
    const dimensions = await page.evaluate(() => ({
      clientWidth: document.documentElement.clientWidth,
      scrollWidth: document.documentElement.scrollWidth,
      unnamedButtons: [...document.querySelectorAll("button")].filter((button) =>
        button.getClientRects().length > 0 && !button.getAttribute("aria-label") &&
        !button.getAttribute("aria-labelledby") && !button.textContent?.trim()).length,
    }))
    expect(dimensions.scrollWidth).toBeLessThanOrEqual(dimensions.clientWidth + 1)
    expect(dimensions.unnamedButtons).toBe(0)
    await page.keyboard.press("Tab")
    await expect(page.locator(":focus")).toBeVisible()
  }
})

async function mockBusinessSession(page: Page) {
  await page.addInitScript(() => sessionStorage.setItem("after-four.csrf-token", "stage-e-browser-csrf"))
  await page.route("**/api/v1/auth/session-availability", (route) => json(route, { kind: "workforce" }))
  await page.route("**/api/v1/auth/session", (route) => json(route, {
    session: {
      user_id: "user-stage-e",
      brand_id: brandId,
      branch_id: branchId,
      workforce_branch_membership_id: membershipId,
      role_key: "staff",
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
      permission_profile_name: "Stage E test profile",
      permission_profile_version: 1,
      role_key: "staff",
      capability_codes: effectiveCapabilities,
    }],
    selected_membership_id: membershipId,
    version: 0,
  }))
  await page.route("**/api/v1/owner/session", (route) => json(route, { error: { code: "unauthorized" } }, 401))
  await page.route("**/api/v1/platform/root/session", (route) => json(route, { error: { code: "unauthorized" } }, 401))
  await page.route("**/api/v1/pos/catalog-contexts", (route) => json(route, {
    data: {
      type: "pos_catalog_context_directory", id: brandId,
      attributes: {
        brand_name: "After four",
        brands: [{ id: brandId, name: "After four", branches: [{
          id: branchId, name: "Hai Bà Trưng", timezone_name: "Asia/Ho_Chi_Minh",
        }] }],
      },
    },
  }))
}

async function mockOwnerSession(page: Page) {
  await page.addInitScript(() => sessionStorage.setItem("after-four.owner-csrf-token", "stage-e-owner-csrf"))
  await page.route("**/api/v1/**", async (route) => {
    const url = new URL(route.request().url())
    if (url.pathname === "/api/v1/auth/session-availability") return json(route, { kind: "owner" })
    if (url.pathname === "/api/v1/owner/session") {
      return json(route, {
        session: { owner_identity_id: ownerId, brand_id: brandId, selected_branch_id: null },
      })
    }
    if (url.pathname === "/api/v1/owner/session/branches") return json(route, { data: {
      type: "owner_branch_context", id: "owner-branch-context-stage-e",
      attributes: {
        selected_branch_id: branchId, version: 0, role_key: "owner", capability_codes: ["pos.customers.read"],
        branches: [{ id: branchId, name: "Hai Bà Trưng", timezone_name: "Asia/Ho_Chi_Minh" }],
      },
    } })
    if (url.pathname === "/api/v1/owner/dashboard") return json(route, { data: {
      owner: { id: ownerId, display_name: "Owner", email: "owner@example.test" },
      brand: { id: brandId, name: "After four", slug: "after-four", status: "active" },
      branches: [{ id: branchId, name: "Hai Bà Trưng", status: "active", timezone_name: "Asia/Ho_Chi_Minh" }],
      kpis: {}, recent_activity: [],
    } })
    if (url.pathname === `/api/v1/branches/${branchId}/customers?q=0901234567`) return json(route, { data: [{
      id: customerId, display_name: "Khách thử nghiệm", phone: "0901234567", phone_masked: "•••• 4567",
      lifecycle_status: "active", contact_verification_state: "unverified", preferred_language: "vi", version: 0,
    }] })
    if (url.pathname === `/api/v1/branches/${branchId}/customers/${customerId}`) return json(route, { data: customerProfile() })
    if (url.pathname === `/api/v1/branches/${branchId}/customers/${customerId}/purchase-history`) return json(route, {
      data: [{ id: "66666666-6666-4666-8666-666666666666", branch_id: branchId, order_number: "AF-000042", status: "completed", gross_total_amount: 125000, loyalty_redemption_amount: 10000, paid_amount: 115000, refunded_amount: 0, revenue_amount: 115000, currency_code: "VND", created_at: "2026-12-14T01:00:00Z" }],
      meta: { total_revenue_amount: 115000 },
    })
    if (url.pathname === "/api/v1/auth/session" || url.pathname === "/api/v1/platform/root/session") {
      return json(route, { error: { code: "unauthorized" } }, 401)
    }
    if (url.pathname === "/api/v1/owner/administration/dashboard") return json(route, { data: {
      owner: { id: ownerId, display_name: "Owner", email: "owner@example.test" },
      memberships: [{ id: "membership-stage-e", status: "active", brand: {
        id: brandId, name: "After four", slug: "after-four", status: "active",
      } }], owner_memberships: [], credentials: [], counts: {},
    } })
    if (url.pathname === "/api/v1/owner/brand/branches") return json(route, { branches: [
      { id: branchId, name: "Hai Bà Trưng", status: "active", timezone_name: "Asia/Ho_Chi_Minh" },
      { id: secondBranchId, name: "Cửa Đại", status: "suspended", timezone_name: "Asia/Ho_Chi_Minh" },
    ] })
    if (url.pathname === "/api/v1/owner/administration/branch-onboarding") return json(route, { data: { onboarding: [{
      id: "onboarding-stage-e", branch_id: secondBranchId, onboarding_status: "configuring", version: 0,
      ready: false, operational_settings: {}, prerequisites: {
        operational_settings_valid: true, manager_assigned: false,
        published_menu_present: false, local_assortment_present: false,
      },
    }] } })
    if (url.pathname === "/api/v1/owner/administration/integrations") return json(route, { data: { integrations: [
      { code: "resend_email", provider: "resend", status: "configuration_required", configuration: {
        delivery_enabled: false, api_key_present: false, webhook_signing_secret_present: false,
        sender_address_present: false, runtime_configuration_valid: false,
      }, operations: { overdue_delivery_count: 0, stale_lease_count: 0,
        orphaned_provider_event_count: 0, active_suppression_count: 0 } },
      { code: "customer_marketing_sms", provider: "not_selected", status: "gated",
        reason: "Named provider and legal review required." },
    ] } })
    if (url.pathname === "/api/v1/owner/administration/growth-overview") return json(route, { data: {
      branches: [
        growthRow(branchId, "Hai Bà Trưng", "active", 200000),
        growthRow(secondBranchId, "Cửa Đại", "suspended", 90000),
      ], totals: { active_customers: 3, open_privacy_cases: 1, outstanding_loyalty_points: 22 },
    } })
    return json(route, { error: { code: "not_found" } }, 404)
  })
}

function customerProfile() {
  return {
    id: customerId, display_name: "Khách thử nghiệm", phone: "0901234567", phone_masked: "•••• 4567",
    lifecycle_status: "active", contact_verification_state: "unverified", preferred_language: "vi",
    version: 0, email_present: false, consent: { marketing_email: "withdrawn" },
    retention_policy_code: "purpose-based-review-v1", retention_review_due_at: "2027-12-14T01:00:00Z",
    privacy_cases: [], loyalty: {
      id: "loyalty-stage-e", customer_id: customerId, status: "active", points_balance: 12,
      movement_sequence: 1, version: 0, entries: [{
        id: "ledger-stage-e", branch_id: branchId, sequence_number: 1, movement_type: "earn",
        points_delta: 12, balance_after: 12, reason: "Eligible completed Payment",
        effective_at: "2026-12-14T01:00:00Z",
      }],
    },
  }
}

function growthRow(id: string, name: string, status: string, gross: number) {
  return {
    branch: { id, name, status }, customer_profiles_created: id === branchId ? 2 : 1,
    orders: id === branchId ? 2 : 1, gross_sales_vnd: gross, loyalty_redemption_vnd: 10000,
    successful_payment_vnd: gross - 10000, refunded_vnd: 0,
  }
}

async function json(route: Route, body: unknown, status = 200) {
  await route.fulfill({ status, contentType: "application/json", body: JSON.stringify(body) })
}
