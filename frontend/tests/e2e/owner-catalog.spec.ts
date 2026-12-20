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
  let createdProduct: Record<string, unknown> | null = null
  await mockOwnerCatalog(page, {
    onProductCreate: (attributes) => { createdProduct = attributes },
  })
  await page.goto("/owner/menu")
  await page.getByRole("button", { name: "Món mới" }).first().click()
  await expect(page.getByRole("dialog")).toBeVisible()
  await page.getByRole("dialog").getByRole("radio", { name: /Món mới/ }).click()
  await page.getByRole("dialog").getByRole("button", { name: "Tiếp tục" }).click()

  const productSection = page.getByRole("region", { name: "Sản phẩm", exact: true })
  const productForm = productSection.locator("form").first()
  await productForm.getByRole("combobox", { name: "Danh mục" }).click()
  await page.getByRole("option", { name: "Nước uống" }).click()
  await productForm.getByLabel("Mã").fill("TRA-DAO-CAM-SA")
  await productForm.getByLabel("Tên").fill("Trà đào cam sả")
  await productForm.getByRole("button", { name: "Tạo sản phẩm" }).click()

  await expect.poll(() => createdProduct).toEqual({ category_id: categoryId, code: "TRA-DAO-CAM-SA", name: "Trà đào cam sả" })
  await expect(page.getByText("Đã tạo sản phẩm ở trạng thái nháp.", { exact: true })).toBeVisible()
  await expect(page.getByRole("group", { name: "Trà đào cam sả TRA-DAO-CAM-SA" }).getByText("Vòng đời sản phẩm đang chờ chính sách của Chủ sở hữu", { exact: false })).toBeVisible()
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
  onProductCreate?: (attributes: Record<string, unknown>) => void
  catalogGate?: Promise<void>
  catalogError?: boolean
}

async function mockOwnerCatalog(page: Page, options: CatalogOptions = {}) {
  let products = [
    { id: productId, brand_id: brandId, category_id: categoryId, code: "TRA-DAO", name: "Trà đào cam sả", description: "", lifecycle_status: "draft", lock_version: 0 },
    { id: "00000000-0000-4000-8000-00000000000e", brand_id: brandId, category_id: categoryId, code: "CA-PHE-SUA", name: "Cà phê sữa", description: "", lifecycle_status: "draft", lock_version: 0 },
  ]
  await page.addInitScript(() => sessionStorage.setItem("after-four.owner-csrf-token", "owner-catalog-csrf"))
  await page.route("**/api/v1/**", async (route) => {
    const request = route.request()
    const path = new URL(request.url()).pathname
    if (path === "/api/v1/owner/session") return json(route, { session: { owner_identity_id: ownerId, brand_id: brandId, selected_branch_id: branchId } })
    if (path === "/api/v1/owner/dashboard") return json(route, { brand: { id: brandId, name: "After four", slug: "after-four", status: "active" }, branches: { total: 1, active: 1, suspended: 0, closed: 0, items: [{ id: branchId, name: "Hai Bà Trưng", timezone_name: "Asia/Ho_Chi_Minh", status: "active" }] }, workforce: { total: 0, managers: 0, staff: 0, active: 0, inactive: 0 }, permissions: { profiles: 0, published_profiles: 0, assigned_memberships: 0, unassigned_accounts: 0 } })
    if (path === "/api/v1/owner/session/branches") return json(route, { data: { type: "owner_branch_context", id: "owner-branch-context", attributes: { selected_branch_id: branchId, version: 1, role_key: "owner", capability_codes: [], branches: [{ id: branchId, name: "Hai Bà Trưng", timezone_name: "Asia/Ho_Chi_Minh" }] } } })
    if (path.includes("/catalog-administration")) {
      if (options.catalogGate) await options.catalogGate
      if (options.catalogError) return json(route, { error: { code: "catalog_unavailable", message: "Không thể tải danh mục." } }, 503)
      return json(route, catalogPayload(products))
    }
    if (path.endsWith("/catalog/products") && request.method() === "POST") {
      const body = request.postDataJSON() as { data?: Record<string, unknown> }
      const attributes = body.data ?? {}
      options.onProductCreate?.(attributes)
      products = [...products, { id: "00000000-0000-4000-8000-00000000000f", brand_id: brandId, category_id: categoryId, code: String(attributes.code), name: String(attributes.name), description: null, lifecycle_status: "draft", lock_version: 0 }]
      return json(route, { data: { type: "catalog_product", id: "new-product", attributes } }, 201)
    }
    if (path === "/api/v1/auth/session" || path === "/api/v1/platform/root/session") return json(route, { error: { code: "authentication_required" } }, 401)
    return json(route, { error: { code: "not_found" } }, 404)
  })
}

function catalogPayload(products: unknown[]) {
  return { data: { type: "catalog_administration", id: brandId, attributes: {
    brand_id: brandId,
    branch_id: branchId,
    categories: [{ id: categoryId, brand_id: brandId, code: "NUOC-UONG", name: "Nước uống", position: 1, lifecycle_status: "active", lock_version: 0 }],
    products,
    variants: [],
    modifier_groups: [],
    modifier_applications: [],
    price_versions: [],
    branch_assortment: [],
    branch_menu: null,
    collection_bounds: { limits: {}, truncated: [] },
    policy_gates: { price_publication: "owner_decision_required", price_publication_decision: "CATALOG_EXACT_PRICE_PUBLICATION_AUTHORITY" },
  } } }
}

async function json(route: Route, body: unknown, status = 200) {
  await route.fulfill({ status, contentType: "application/json", body: JSON.stringify(body) })
}
