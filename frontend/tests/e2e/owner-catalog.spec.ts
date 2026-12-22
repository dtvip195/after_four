import { expect, test, type Page, type Route } from "@playwright/test"

const ownerId = "00000000-0000-4000-8000-000000000001"
const brandId = "00000000-0000-4000-8000-00000000000a"
const branchId = "00000000-0000-4000-8000-00000000000b"
const categoryId = "00000000-0000-4000-8000-00000000000c"
const productId = "00000000-0000-4000-8000-00000000000d"

test("Owner xem danh mục theo Brand/Branch và lọc món bằng dữ liệu thật từ API", async ({ page }) => {
  await mockOwnerCatalog(page)
  await page.goto("/owner/menu")

  await expect(page.getByRole("heading", { name: "Thực đơn", exact: true })).toBeVisible()
  await expect(page.getByText("After four", { exact: true }).first()).toBeVisible()
  await expect(page.locator('select[aria-label="Chi nhánh đang xem"] option:checked').first()).toHaveText("Hai Bà Trưng")
  await expect(page.locator("table").getByText("Trà đào cam sả", { exact: true })).toBeVisible()
  await expect(page.getByText(brandId, { exact: true })).toHaveCount(0)
  await expect(page.getByText("CATALOG_EXACT_PRICE_PUBLICATION_AUTHORITY", { exact: true })).toHaveCount(0)

  await page.getByLabel("Tìm món theo mã hoặc tên").fill("đào cam")
  await expect(page.getByText("Trà đào cam sả", { exact: true }).first()).toBeVisible()
  await expect(page.getByText("Cà phê sữa", { exact: true })).toHaveCount(0)

  await page.getByLabel("Trạng thái bán").click()
  await page.getByRole("option", { name: "Đang hoạt động" }).click()
  await expect(page.getByText("Không có món phù hợp", { exact: true })).toBeVisible()
})

test("Owner tạo món nháp qua API Owner và không giả lập trạng thái bán", async ({ page }) => {
  const mutations: Array<{ path: string; method: string; attributes: Record<string, unknown> }> = []
  await mockOwnerCatalog(page, {
    onMutation: (mutation) => { mutations.push(mutation) },
  })
  await page.goto("/owner/menu")
  await page.getByRole("button", { name: "Món mới" }).first().click()
  await expect(page.getByRole("dialog")).toBeVisible()
  const dialogColors = await page.getByRole("dialog").evaluate((dialog) => {
    const content = getComputedStyle(dialog)
    const buttons = Array.from(dialog.querySelectorAll<HTMLElement>("button"))
    return {
      background: content.backgroundColor,
      foreground: content.color,
      primaryButton: buttons.find((button) => button.textContent?.includes("Tiếp tục"))
        ? getComputedStyle(buttons.find((button) => button.textContent?.includes("Tiếp tục"))!).backgroundColor
        : "",
    }
  })
  expect(dialogColors.background).toBe("rgb(255, 255, 255)")
  expect(dialogColors.primaryButton).toBe("rgb(11, 102, 195)")
  await page.getByRole("dialog").getByRole("radio", { name: /Món mới/ }).click()
  const dialog = page.getByRole("dialog")
  await dialog.getByLabel("Tên món").fill("Trà đào cam sả")
  await dialog.getByLabel("Mã món").fill("TRA-DAO-CAM-SA")
  await dialog.getByRole("combobox", { name: "Nhóm món" }).click()
  await page.getByRole("option", { name: "Nước uống" }).click()
  await dialog.getByRole("tab", { name: "Giá và phạm vi bán" }).click()
  await dialog.getByLabel("Giá bán (VND)").fill("45000")
  await dialog.getByLabel("Mã phiên bản").fill("TRA-DAO-CAM-SA-STD")
  await dialog.getByRole("button", { name: "Lưu", exact: true }).click()

  await expect(page.getByText("Đã tạo món, giá nháp và phạm vi chi nhánh.", { exact: false })).toBeVisible()
  await expect.poll(() => mutations.filter(({ method }) => method === "POST").length).toBe(3)
  expect(mutations.find(({ path, method }) => path.endsWith("/catalog/products") && method === "POST")?.attributes).toEqual({
    category_id: categoryId,
    code: "TRA-DAO-CAM-SA",
    name: "Trà đào cam sả",
  })
  expect(mutations.find(({ path, method }) => path.endsWith("/catalog/variants") && method === "POST")?.attributes).toEqual({
    product_id: "new-product",
    code: "TRA-DAO-CAM-SA-STD",
    name: "Mặc định",
    customer_visible: true,
  })
  expect(mutations.find(({ path, method }) => path.includes("/price-versions") && method === "POST")?.attributes).toMatchObject({ variant_id: "new-variant", amount_minor: "45000" })
  expect(mutations.find(({ path, method }) => path.endsWith("/catalog/assortment") && method === "PUT")?.attributes).toEqual({ variant_id: "new-variant", included: true, available: true, position: 0 })
  await expect(page.getByText("Trà đào cam sả", { exact: true }).first()).toBeVisible()

  await page.getByRole("button", { name: "Món mới" }).first().click()
  const validationDialog = page.getByRole("dialog")
  await validationDialog.getByRole("radio", { name: /Món mới/ }).click()
  await validationDialog.getByRole("button", { name: "Lưu", exact: true }).click()
  await expect(validationDialog.getByText("Tên món là bắt buộc.", { exact: true })).toBeVisible()
  await expect(validationDialog.getByText("Mã món là bắt buộc.", { exact: true })).toBeVisible()
})

test("Owner Catalog có loading, lỗi tiếng Việt và responsive không tràn ngang", async ({ page }) => {
  let releaseCatalog: (() => void) | undefined
  const catalogGate = new Promise<void>((resolve) => { releaseCatalog = resolve })
  await mockOwnerCatalog(page, { catalogGate })
  await page.goto("/owner/menu")
  await expect(page.getByLabel("Đang tải danh mục")).toBeVisible()
  releaseCatalog?.()
  await expect(page.getByText("Trà đào cam sả", { exact: true }).first()).toBeVisible()

  for (const viewport of [{ width: 1440, height: 900 }, { width: 768, height: 1024 }, { width: 390, height: 844 }]) {
    await page.setViewportSize(viewport)
    await page.goto("/owner/menu")
    await expect(page.getByRole("heading", { name: "Thực đơn", exact: true })).toBeVisible()
    const dimensions = await page.evaluate(() => ({ clientWidth: document.documentElement.clientWidth, scrollWidth: document.documentElement.scrollWidth }))
    expect(dimensions.scrollWidth, `Catalog overflows at ${viewport.width}px`).toBeLessThanOrEqual(dimensions.clientWidth + 1)
    if (viewport.width < 1280) {
      await page.getByRole("button", { name: "Mở điều hướng chủ sở hữu" }).click()
      await expect(page.getByRole("dialog").getByRole("link", { name: "Thực đơn" })).toBeVisible()
      await page.keyboard.press("Escape")
    }
  }

  await page.unrouteAll({ behavior: "ignoreErrors" })
  await mockOwnerCatalog(page, { catalogError: true })
  await page.goto("/owner/menu")
  await expect(page.getByRole("alert")).toContainText("Không thể hoàn tất thao tác")
})

type CatalogOptions = {
  onMutation?: (mutation: { path: string; method: string; attributes: Record<string, unknown> }) => void
  catalogGate?: Promise<void>
  catalogError?: boolean
}

async function mockOwnerCatalog(page: Page, options: CatalogOptions = {}) {
  let products = [
    { id: productId, brand_id: brandId, category_id: categoryId, code: "TRA-DAO", name: "Trà đào cam sả", description: "", lifecycle_status: "draft", lock_version: 0 },
    { id: "00000000-0000-4000-8000-00000000000e", brand_id: brandId, category_id: categoryId, code: "CA-PHE-SUA", name: "Cà phê sữa", description: "", lifecycle_status: "draft", lock_version: 0 },
  ]
  let variants: unknown[] = []
  let priceVersions: unknown[] = []
  let branchAssortment: unknown[] = []
  await page.addInitScript(() => sessionStorage.setItem("after-four.owner-csrf-token", "owner-catalog-csrf"))
  await page.route("**/api/v1/**", async (route) => {
    const request = route.request()
    const path = new URL(request.url()).pathname
    if (path === "/api/v1/auth/session-availability") return route.fulfill({ json: { kind: "owner" } })
    if (path === "/api/v1/owner/session") return json(route, { session: { owner_identity_id: ownerId, brand_id: brandId, selected_branch_id: branchId } })
    if (path === "/api/v1/owner/dashboard") return json(route, { brand: { id: brandId, name: "After four", slug: "after-four", status: "active" }, branches: { total: 1, active: 1, suspended: 0, closed: 0, items: [{ id: branchId, name: "Hai Bà Trưng", timezone_name: "Asia/Ho_Chi_Minh", status: "active" }] }, workforce: { total: 0, managers: 0, staff: 0, active: 0, inactive: 0 }, permissions: { profiles: 0, published_profiles: 0, assigned_memberships: 0, unassigned_accounts: 0 } })
    if (path === "/api/v1/owner/session/branches") return json(route, { data: { type: "owner_branch_context", id: "owner-branch-context", attributes: { selected_branch_id: branchId, version: 1, role_key: "owner", capability_codes: [], branches: [{ id: branchId, name: "Hai Bà Trưng", timezone_name: "Asia/Ho_Chi_Minh" }] } } })
    if (path.includes("/catalog-administration")) {
      if (options.catalogGate) await options.catalogGate
      if (options.catalogError) return json(route, { error: { code: "catalog_unavailable", message: "Không thể tải danh mục." } }, 503)
      return json(route, catalogPayload(products, variants, priceVersions, branchAssortment))
    }
    if (path.endsWith("/catalog/products") && request.method() === "POST") {
      const body = request.postDataJSON() as { data?: Record<string, unknown> }
      const attributes = body.data ?? {}
      options.onMutation?.({ path, method: request.method(), attributes })
      products = [...products, { id: "new-product", brand_id: brandId, category_id: categoryId, code: String(attributes.code), name: String(attributes.name), description: null, lifecycle_status: "draft", lock_version: 0 }]
      return json(route, { data: { type: "catalog_product", id: "new-product", attributes: { ...attributes, lock_version: 0 } } }, 201)
    }
    if (path.endsWith("/catalog/variants") && request.method() === "POST") {
      const body = request.postDataJSON() as { data?: Record<string, unknown> }
      const attributes = body.data ?? {}
      options.onMutation?.({ path, method: request.method(), attributes })
      variants = [...variants, { id: "new-variant", brand_id: brandId, product_id: "new-product", code: String(attributes.code), name: String(attributes.name), position: 0, lifecycle_status: "draft", customer_visible: true, lock_version: 0 }]
      return json(route, { data: { type: "catalog_variant", id: "new-variant", attributes: { ...attributes, lock_version: 0 } } }, 201)
    }
    if (path.includes("/price-versions") && request.method() === "POST") {
      const body = request.postDataJSON() as { data?: Record<string, unknown> }
      const attributes = body.data ?? {}
      options.onMutation?.({ path, method: request.method(), attributes })
      priceVersions = [...priceVersions, { id: "new-price", brand_id: brandId, branch_id: branchId, variant_id: String(attributes.variant_id), created_by_actor_id: null, creation_request_id: "request-new-price", creation_provenance_status: "future_actor_bound", amount_minor: String(attributes.amount_minor), currency_code: "VND", lifecycle_status: "draft", effective_from: String(attributes.effective_from), effective_until: null, submitted_at: null, published_at: null, cancelled_at: null, publication_decision_reference: null, lock_version: 0 }]
      return json(route, { data: { type: "catalog_price_version", id: "new-price", attributes: { ...attributes, lock_version: 0 } } }, 201)
    }
    if (path.endsWith("/catalog/assortment") && request.method() === "PUT") {
      const body = request.postDataJSON() as { data?: Record<string, unknown> }
      const attributes = body.data ?? {}
      options.onMutation?.({ path, method: request.method(), attributes })
      branchAssortment = [...branchAssortment, { id: "new-assortment", brand_id: brandId, branch_id: branchId, variant_id: String(attributes.variant_id), included: true, available: true, position: 0, lock_version: 0 }]
      return json(route, { data: { type: "catalog_assortment", id: "new-assortment", attributes: { ...attributes, lock_version: 0 } } }, 200)
    }
    if (path === "/api/v1/auth/session" || path === "/api/v1/platform/root/session") return json(route, { error: { code: "authentication_required" } }, 401)
    return json(route, { error: { code: "not_found" } }, 404)
  })
}

function catalogPayload(products: unknown[], variants: unknown[] = [], priceVersions: unknown[] = [], branchAssortment: unknown[] = []) {
  return { data: { type: "catalog_administration", id: brandId, attributes: {
    brand_id: brandId,
    branch_id: branchId,
    categories: [{ id: categoryId, brand_id: brandId, code: "NUOC-UONG", name: "Nước uống", position: 1, lifecycle_status: "active", lock_version: 0 }],
    products,
    variants,
    modifier_groups: [],
    modifier_applications: [],
    price_versions: priceVersions,
    branch_assortment: branchAssortment,
    branch_menu: null,
    collection_bounds: { limits: {}, truncated: [] },
    policy_gates: { price_publication: "owner_decision_required", price_publication_decision: "CATALOG_EXACT_PRICE_PUBLICATION_AUTHORITY" },
  } } }
}

async function json(route: Route, body: unknown, status = 200) {
  await route.fulfill({ status, contentType: "application/json", body: JSON.stringify(body) })
}
