import { expect, test } from "@playwright/test"

import {
  revokeCatalogSessions,
  seedCatalogFixture,
  signIn,
  signInAs,
  loadCatalogContext,
} from "./catalog-test-support"

test("Manager manages Catalog drafts and POS consumes the real safely-unavailable menu", async ({ page }) => {
  const fixture = seedCatalogFixture()
  const suffix = Date.now().toString(36).toUpperCase()
  const categoryCode = `E2E_CAT_${suffix}`
  const productCode = `E2E_PRODUCT_${suffix}`
  const variantCode = `E2E_VARIANT_${suffix}`
  const categoryName = `E2E Coffee ${suffix}`
  const productName = `E2E Product ${suffix}`
  const variantName = `E2E Regular ${suffix}`
  const modifierGroupCode = `E2E_GROUP_${suffix}`
  const modifierGroupName = `E2E Sugar ${suffix}`
  const modifierOptionCode = `E2E_OPTION_${suffix}`
  const modifierOptionName = `E2E Normal ${suffix}`

  await signIn(page, fixture)
  await loadCatalogContext(page)

  const categories = page.getByRole("region", { name: "Danh mục" })
  await categories.getByLabel("Mã").first().fill(categoryCode)
  await categories.getByLabel("Tên").first().fill(categoryName)
  await categories.getByRole("button", { name: "Tạo", exact: true }).click()
  await expect(categories.getByText(categoryCode)).toBeVisible()
  const categoryCard = page.getByRole("group", { name: `${categoryName} ${categoryCode}` })
  await categoryCard.getByRole("button", { name: "Kích hoạt" }).click()
  await expect(page.getByText("Đã chuyển sang trạng thái kích hoạt.")).toBeVisible()

  const products = page.getByRole("region", { name: "Sản phẩm" })
  await products.getByRole("combobox", { name: "Danh mục", exact: true }).click()
  await page.getByRole("option", { name: categoryName, exact: true }).click()
  await products.getByLabel("Mã").first().fill(productCode)
  await products.getByLabel("Tên").first().fill(productName)
  await products.getByRole("button", { name: "Tạo sản phẩm" }).click()
  await expect(products.getByText(productCode)).toBeVisible()

  const variants = page.getByRole("region", { name: "Biến thể" })
  await variants.getByRole("combobox", { name: "Sản phẩm", exact: true }).click()
  await page.getByRole("option", { name: productName, exact: true }).click()
  await variants.getByLabel("Mã").first().fill(variantCode)
  await variants.getByLabel("Tên").first().fill(variantName)
  await variants.getByRole("button", { name: "Tạo biến thể" }).click()
  await expect(variants.getByText(variantCode)).toBeVisible()
  const variantCard = page.getByRole("group", { name: `${variantName} ${variantCode}` })
  await variantCard.getByRole("button", { name: "Kích hoạt" }).click()
  await expect(page.getByText("Đã chuyển sang trạng thái kích hoạt.")).toBeVisible()

  await page.getByRole("tab", { name: "Tùy chọn" }).click()
  let modifierRegion = page.getByRole("region", { name: "Nhóm tùy chọn và lựa chọn" })
  await modifierRegion.getByLabel("Mã nhóm", { exact: true }).fill(modifierGroupCode)
  await modifierRegion.getByLabel("Tên nhóm", { exact: true }).fill(modifierGroupName)
  await modifierRegion.getByRole("button", { name: "Tạo nhóm" }).click()
  await page.reload()
  await page.getByRole("tab", { name: "Tùy chọn" }).click()
  modifierRegion = page.getByRole("region", { name: "Nhóm tùy chọn và lựa chọn" })
  await modifierRegion.getByLabel("Nhóm", { exact: true }).click()
  await page.getByRole("option", { name: modifierGroupName, exact: true }).click()
  await modifierRegion.getByLabel("Mã lựa chọn", { exact: true }).fill(modifierOptionCode)
  await modifierRegion.getByLabel("Tên lựa chọn", { exact: true }).fill(modifierOptionName)
  await modifierRegion.getByRole("button", { name: "Tạo lựa chọn" }).click()
  await expect(page.getByRole("group", { name: `${modifierOptionName} ${modifierOptionCode}` })).toBeVisible()

  const applicability = page.getByRole("region", { name: "Phạm vi áp dụng" })
  await applicability.getByRole("combobox", { name: "Nhóm", exact: true }).click()
  await page.getByRole("option", { name: modifierGroupName, exact: true }).click()
  await applicability.getByRole("combobox", { name: "Sản phẩm", exact: true }).click()
  await page.getByRole("option", { name: productName, exact: true }).click()
  await applicability.getByRole("combobox", { name: "Biến thể (tùy chọn)", exact: true }).click()
  await page.getByRole("option", { name: variantName, exact: true }).click()
  await applicability.getByRole("button", { name: "Áp dụng nhóm" }).click()
  await expect(page.getByText("Đã cập nhật phạm vi tùy chọn.")).toBeVisible()

  await page.getByRole("tab", { name: "Giá và Chi nhánh" }).click()
  await page.getByRole("combobox", { name: "Biến thể", exact: true }).click()
  await page.getByRole("option", { name: new RegExp(`${variantName}.*${variantCode}`) }).click()
  await page.getByLabel("Số tiền VND").fill("33000")
  await page.getByLabel("Hiệu lực từ (UTC)").fill("2030-01-01T08:00")
  await page.getByRole("button", { name: "Tạo giá nháp" }).click()
  await expect(page.getByText("Đã tạo giá nháp; giá chưa được bán.")).toBeVisible()
  await expect(page.getByText("Đã xác minh người tạo · gắn tác nhân").last()).toBeVisible()
  await page.getByRole("button", { name: "Gửi duyệt" }).last().click()
  await expect(page.getByText("Đã gửi giá để duyệt; vẫn chưa phải giá bán.")).toBeVisible()
  await expect(page.getByRole("button", { name: "Công bố bị khóa" }).last()).toBeDisabled()

  const assortmentCard = page.getByRole("group", { name: `Danh sách hàng ${variantName}` })
  await assortmentCard.getByLabel("Đưa vào").click()
  await expect(page.getByText(`Đã cập nhật danh sách hàng cho ${variantName}.`)).toBeVisible()
  await page.getByRole("button", { name: "Xem trước dữ liệu thật" }).click()
  await expect(page.getByRole("region", { name: "Xem trước thực đơn Chi nhánh" })).toContainText("Chưa có giá công bố hiệu lực")

  await page.getByRole("link", { name: "POS", exact: true }).click()
  await expect(page.getByRole("heading", { name: "Bán hàng tại quầy" })).toBeVisible()
  await expect(page.getByText(productName, { exact: true })).toBeVisible()
  await expect(page.getByText("Chưa có giá").first()).toBeVisible()
  await expect(page.getByRole("button", { name: "Tạo đơn nháp" })).toBeVisible()
})

test("Catalog and POS layouts stay within mobile and desktop viewports", async ({ page }) => {
  const fixture = seedCatalogFixture()
  await signIn(page, fixture)
  await loadCatalogContext(page)

  for (const viewport of [{ width: 390, height: 844 }, { width: 1440, height: 900 }]) {
    await page.setViewportSize(viewport)
    const dimensions = await page.evaluate(() => ({
      client: document.documentElement.clientWidth,
      scroll: document.documentElement.scrollWidth,
    }))
    expect(dimensions.scroll).toBeLessThanOrEqual(dimensions.client + 1)
  }
})

test("Branch Staff resolves trusted POS context, reads every menu page, and loses access after revocation", async ({ page }) => {
  const fixture = seedCatalogFixture()
  await signInAs(page, fixture, fixture.staff_username)

  await page.goto("/orders")
  await page.getByRole("link", { name: "POS", exact: true }).click()
  await expect(page.getByRole("heading", { name: "Bán hàng tại quầy" })).toBeVisible()
  await expect(page.getByLabel("Chi nhánh vận hành")).toContainText("Playwright Branch")

  await page.getByLabel("Tìm món").fill("Paginated Product 001")
  await expect(page.getByText("9.007.199.254.740.993 ₫", { exact: true })).toBeVisible()
  await page.getByLabel("Tìm món").fill(fixture.last_product_name)
  await expect(page.getByText(fixture.last_product_name, { exact: true })).toBeVisible()

  const otherBranchStatus = await page.evaluate(async (branchId) => {
    const response = await fetch(`/api/v1/branches/${branchId}/menu?page[limit]=50`)
    return response.status
  }, fixture.other_branch_id)
  expect(otherBranchStatus).toBe(404)

  revokeCatalogSessions(fixture.staff_username)
  const revokedStatus = await page.evaluate(async (branchId) => {
    const response = await fetch(`/api/v1/branches/${branchId}/menu?page[limit]=50`)
    return response.status
  }, fixture.branch_id)
  expect(revokedStatus).toBe(401)
  await page.reload()
  await expect(page).toHaveURL(/\/sign-in$/)
})

test("unassigned Staff cannot infer a Branch or access POS", async ({ page }) => {
  const fixture = seedCatalogFixture()
  await signInAs(page, fixture, fixture.unassigned_username)

  await page.goto("/pos")
  await expect(page.getByRole("heading", { name: "Không có quyền truy cập" })).toBeVisible()
  await expect(page.getByText("Không có Chi nhánh được cấp quyền")).toBeVisible()
  await expect(page.getByLabel("Chi nhánh vận hành")).toHaveCount(0)
})
