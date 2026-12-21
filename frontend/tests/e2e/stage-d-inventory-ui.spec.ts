import { expect, test, type Route } from "@playwright/test"

const branchId = "11111111-1111-4111-8111-111111111111"
const materialId = "22222222-2222-4222-8222-222222222222"
const recipeId = "33333333-3333-4333-8333-333333333333"
const brandId = "44444444-4444-4444-8444-444444444444"
const membershipId = "55555555-5555-4555-8555-555555555555"
const effectiveCapabilities = ["pos.inventory.read"]

test.beforeEach(async ({ page }) => {
  await page.addInitScript(() => sessionStorage.setItem("after-four.csrf-token", "stage-d-browser-csrf"))
  await page.route("**/api/v1/auth/session-availability", (route) => json(route, { kind: "workforce" }))
  await page.route("**/api/v1/auth/session", (route) => json(route, {
    session: {
      user_id: "user-stage-d",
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
      permission_profile_name: "Stage D test profile",
      permission_profile_version: 1,
      role_key: "staff",
      capability_codes: effectiveCapabilities,
    }],
    selected_membership_id: membershipId,
    version: 0,
  }))
  await page.route("**/api/v1/owner/session", (route) => json(route, { error: { code: "unauthorized" } }, 401))
  await page.route("**/api/v1/platform/root/session", (route) => json(route, { error: { code: "unauthorized" } }, 401))
  await page.route("**/api/v1/workforce/notifications**", (route) => json(route, { data: { notifications: [], unread_count: 0 }, meta: { page: 1, per_page: 1, total_count: 0, total_pages: 0 } }))
  await page.route("**/api/v1/pos/catalog-contexts", (route) => json(route, {
    data: {
      type: "pos_catalog_context_directory",
      id: brandId,
      attributes: {
        brand_name: "After four",
        brands: [{ id: brandId, name: "After four", branches: [{ id: branchId, name: "Hai Bà Trưng", timezone_name: "Asia/Ho_Chi_Minh" }] }],
      },
    },
  }))
})

test("inventory workspace preserves unknown, unvalued, recipe approval and management-cost semantics", async ({ page }) => {
  await page.route(inventoryUrl(), (route) => json(route, workspace()))
  await page.route(`**/api/v1/branches/${branchId}/inventory/cost-report`, (route) => json(route, costReport()))

  await page.goto("/inventory")
  await expect(page.getByRole("heading", { name: "Kho & giá vốn quản trị" })).toBeVisible()
  await expect(page.getByText("Chưa có kiểm đếm đầu kỳ đã duyệt")).toBeVisible()
  await expect(page.getByText("Chưa khởi tạo", { exact: true })).toBeVisible()
  await expect(page.getByText("Thiếu bằng chứng giá")).toBeVisible()

  await page.getByRole("tab", { name: "Công thức" }).click()
  await expect(page.getByText("Nháp", { exact: true })).toBeVisible()
  await expect(page.getByText("định mức nguyên liệu đề xuất không tự động được duyệt", { exact: false })).toBeVisible()

  await page.getByRole("tab", { name: "Giá vốn" }).click()
  await page.getByRole("button", { name: "Tải báo cáo giá vốn" }).click()
  await expect(page.getByText("Không khả dụng", { exact: true })).toHaveCount(1)
  await expect(page.getByText("Thiếu dữ liệu đầu vào")).toHaveCount(1)
  await expect(page.getByText("Biên lợi nhuận gộp quản trị").locator("..")).toContainText("0.0 VND")
  await expect(page.getByText("Góc nhìn quản trị, không phải báo cáo kế toán theo luật định")).toBeVisible()
})

test("Stage D inventory fits phone, tablet and desktop with named touch-sized controls", async ({ page }) => {
  await page.route(inventoryUrl(), (route) => json(route, workspace()))

  for (const viewport of [{ width: 390, height: 844 }, { width: 768, height: 1024 }, { width: 1440, height: 900 }]) {
    await page.setViewportSize(viewport)
    await page.goto("/inventory")
    await expect(page.getByRole("heading", { name: "Kho & giá vốn quản trị" })).toBeVisible()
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
    expect(result.scrollWidth, `inventory overflows at ${viewport.width}px`).toBeLessThanOrEqual(result.clientWidth + 1)
    expect(result.unnamedButtons).toBe(0)
    expect(result.undersizedActions).toBe(0)
    await page.keyboard.press("Tab")
    await expect(page.locator(":focus")).toBeVisible()
  }
})

test("Recipe authoring sends the backend snake-case component contract", async ({ page }) => {
  const variantId = "77777777-7777-4777-8777-777777777777"
  let submittedBody: unknown
  await page.route(inventoryUrl(), (route) => json(route, workspace()))
  await page.route(`**/api/v1/branches/${branchId}/inventory/recipes`, async (route) => {
    submittedBody = route.request().postDataJSON()
    await json(route, { data: { type: "inventory_recipe_version", id: recipeId, attributes: {} } }, 201)
  })

  await page.goto("/inventory")
  await page.getByRole("tab", { name: "Công thức" }).click()
  await page.getByLabel("Biến thể danh mục").fill(variantId)
  await page.getByLabel("Sản lượng mỗi mẻ").fill("1")
  await page.getByLabel("Đơn vị sản lượng").click()
  await page.getByRole("option", { name: "cái", exact: true }).click()
  await page.getByLabel("Số khẩu phần mỗi mẻ").fill("1")
  await page.getByLabel("Bằng chứng công thức").fill("synthetic-browser-contract-test")
  await page.getByLabel("Vật tư 1").selectOption(materialId)
  await page.getByLabel("Số lượng 1").fill("20")
  await page.getByRole("button", { name: "Ghi nhận chính thức" }).click()

  await expect.poll(() => submittedBody).toEqual({
    data: {
      catalog_variant_id: variantId,
      yield_quantity: "1",
      yield_unit: "each",
      servings_yield: "1",
      evidence_reference: "synthetic-browser-contract-test",
      components: [{ material_id: materialId, quantity: "20", unit: "g" }],
    },
  })
})

function workspace() {
  return {
    data: {
      type: "inventory_workspace",
      id: branchId,
      attributes: {
        materials: [{ id: materialId, version: 0, code: "SYNTH_TEST", name: "Synthetic test material", material_kind: "ingredient", category: "synthetic_test_only", base_unit: "g", purchase_unit: "kg", purchase_to_base_factor: "1000.0", active: true, provenance_classification: "pending_verification", provenance_reference: "synthetic-test-only" }],
        suppliers: [],
        recipes: [{ id: recipeId, version: 0, catalog_variant_id: "44444444-4444-4444-8444-444444444444", version_number: 1, status: "draft", yield_quantity: "1.0", yield_unit: "each", servings_yield: "1.0", evidence_reference: "synthetic-test-formula", components: [{ id: "55555555-5555-4555-8555-555555555555", material_id: materialId, quantity: "20.0", unit: "g", base_quantity: "20.0", base_unit: "g" }], effective_at: null }],
        positions: [{ id: "66666666-6666-4666-8666-666666666666", material_id: materialId, material_code: "SYNTH_TEST", material_name: "Synthetic test material", quantity: "0.0", base_unit: "g", average_unit_cost_vnd: null, state: "not_initialized", movement_sequence: 0, version: 0 }],
        movements: [], receipts: [], stocktakes: [], waste_events: [],
        movement_page: { limit: 50, next_cursor: null },
        source_truth: { recipe_candidates_imported: false, actual_opening_stock_present: false, valuation_method: "moving_weighted_average", management_only: true },
      },
    },
  }
}

function inventoryUrl() {
  return new RegExp(`/api/v1/branches/${branchId}/inventory(?:\\?.*)?$`)
}

function costReport() {
  return {
    data: {
      type: "inventory_cost_report",
      id: branchId,
      attributes: {
        valuation_method: "moving_weighted_average",
        inventory_value_vnd: null,
        inventory_value_assurance: "missing_input",
        actual_consumption_cost_vnd: "0.0",
        actual_consumption_assurance: "verified_internal_source",
        waste_cost_vnd: "0.0",
        waste_cost_assurance: "verified_internal_source",
        recipe_standard_costs: [],
        gross_sales_vnd: "0.0",
        allocated_successful_refunds_vnd: "0.0",
        net_sales_vnd: "0.0",
        sales_assurance: "verified_internal_source",
        sales_reason: "No Inventory consumption occurred in the selected cohort",
        management_margin_vnd: "0.0",
        management_margin_assurance: "verified_internal_source",
        management_margin_reason: "Net historical sales less actual Inventory consumption cost; management estimate, not accounting profit",
        management_contribution_after_waste_vnd: "0.0",
        management_contribution_assurance: "verified_internal_source",
        product_cost_visibility: [],
        cost_trend: [],
      },
    },
  }
}

async function json(route: Route, body: unknown, status = 200) {
  await route.fulfill({ status, contentType: "application/json", body: JSON.stringify(body) })
}
