import { expect, test } from "@playwright/test"

import {
  revokeCatalogSessions,
  seedCatalogFixture,
  signIn,
  signInAs,
  unlockCatalogContext,
} from "./catalog-test-support"

test("Owner manages Catalog and POS consumes the real safely-unavailable menu", async ({ page }) => {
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
  await unlockCatalogContext(page, fixture)

  const categories = page.getByRole("region", { name: "Categories" })
  await categories.getByLabel("Code").first().fill(categoryCode)
  await categories.getByLabel("Tên").first().fill(categoryName)
  await categories.getByRole("button", { name: "Tạo", exact: true }).click()
  await expect(categories.getByText(categoryCode)).toBeVisible()
  const categoryCard = page.getByRole("group", { name: `${categoryName} ${categoryCode}` })
  await categoryCard.getByRole("button", { name: "activate" }).click()
  await expect(page.getByText("Đã áp dụng chuyển trạng thái activate.")).toBeVisible()

  const products = page.getByRole("region", { name: "Products" })
  await products.getByRole("combobox", { name: "Category", exact: true }).click()
  await page.getByRole("option", { name: categoryName, exact: true }).click()
  await products.getByLabel("Code").first().fill(productCode)
  await products.getByLabel("Tên").first().fill(productName)
  await products.getByRole("button", { name: "Tạo Product" }).click()
  await expect(products.getByText(productCode)).toBeVisible()

  const variants = page.getByRole("region", { name: "Variants" })
  await variants.getByRole("combobox", { name: "Product", exact: true }).click()
  await page.getByRole("option", { name: productName, exact: true }).click()
  await variants.getByLabel("Code").first().fill(variantCode)
  await variants.getByLabel("Tên").first().fill(variantName)
  await variants.getByRole("button", { name: "Tạo Variant" }).click()
  await expect(variants.getByText(variantCode)).toBeVisible()
  const variantCard = page.getByRole("group", { name: `${variantName} ${variantCode}` })
  await variantCard.getByRole("button", { name: "activate" }).click()
  await expect(page.getByText("Đã áp dụng chuyển trạng thái activate.")).toBeVisible()

  await page.getByRole("tab", { name: "Modifiers" }).click()
  let modifierRegion = page.getByRole("region", { name: "Modifier Groups & Options" })
  await modifierRegion.getByLabel("Group code", { exact: true }).fill(modifierGroupCode)
  await modifierRegion.getByLabel("Tên Group", { exact: true }).fill(modifierGroupName)
  await modifierRegion.getByRole("button", { name: "Tạo Group" }).click()
  await page.reload()
  await page.getByRole("tab", { name: "Modifiers" }).click()
  modifierRegion = page.getByRole("region", { name: "Modifier Groups & Options" })
  await modifierRegion.getByLabel("Group", { exact: true }).click()
  await page.getByRole("option", { name: modifierGroupName, exact: true }).click()
  await modifierRegion.getByLabel("Option code", { exact: true }).fill(modifierOptionCode)
  await modifierRegion.getByLabel("Tên Option", { exact: true }).fill(modifierOptionName)
  await modifierRegion.getByRole("button", { name: "Tạo Option" }).click()
  await expect(page.getByRole("group", { name: `${modifierOptionName} ${modifierOptionCode}` })).toBeVisible()

  const applicability = page.getByRole("region", { name: "Applicability" })
  await applicability.getByRole("combobox", { name: "Group", exact: true }).click()
  await page.getByRole("option", { name: modifierGroupName, exact: true }).click()
  await applicability.getByRole("combobox", { name: "Product", exact: true }).click()
  await page.getByRole("option", { name: productName, exact: true }).click()
  await applicability.getByRole("combobox", { name: "Variant (tùy chọn)", exact: true }).click()
  await page.getByRole("option", { name: variantName, exact: true }).click()
  await applicability.getByRole("button", { name: "Áp dụng Group" }).click()
  await expect(page.getByText("Đã cập nhật phạm vi Modifier.")).toBeVisible()

  await page.getByRole("tab", { name: "Pricing & Branch" }).click()
  await page.getByRole("combobox", { name: "Variant", exact: true }).click()
  await page.getByRole("option", { name: new RegExp(`${variantName}.*${variantCode}`) }).click()
  await page.getByLabel("Số tiền VND").fill("33000")
  await page.getByLabel("Hiệu lực từ (UTC)").fill("2030-01-01T08:00")
  await page.getByRole("button", { name: "Tạo Draft Price" }).click()
  await expect(page.getByText("Đã tạo Draft Price; giá chưa được bán.")).toBeVisible()
  await page.getByRole("button", { name: "Submit" }).last().click()
  await expect(page.getByText("Đã submit Price; vẫn chưa phải giá bán.")).toBeVisible()
  await expect(page.getByRole("button", { name: "Publish bị khóa" }).last()).toBeDisabled()

  const assortmentCard = page.getByRole("group", { name: `Assortment ${variantName}` })
  await assortmentCard.getByLabel("Included").click()
  await expect(page.getByText(`Đã cập nhật assortment cho ${variantName}.`)).toBeVisible()
  await page.getByRole("button", { name: "Preview thật" }).click()
  await expect(page.getByRole("region", { name: "Branch menu preview" })).toContainText("Chưa có giá published hiệu lực")

  await page.getByRole("link", { name: "POS", exact: true }).click()
  await expect(page.getByRole("heading", { name: "POS Catalog" })).toBeVisible()
  await expect(page.getByText(productName, { exact: true })).toBeVisible()
  await expect(page.getByText("Chưa có giá published").first()).toBeVisible()
  await expect(page.getByText(/menu_not_published/).first()).toBeVisible()
  await expect(page.getByText(/cart, Order hay Payment/)).toBeVisible()
})

test("Catalog and POS layouts stay within mobile and desktop viewports", async ({ page }) => {
  const fixture = seedCatalogFixture()
  await signIn(page, fixture)
  await unlockCatalogContext(page, fixture)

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

  await page.getByRole("link", { name: "POS", exact: true }).click()
  await expect(page.getByRole("heading", { name: "POS Catalog" })).toBeVisible()
  await expect(page.getByLabel("Branch")).toContainText("Playwright Branch")
  await expect(page.getByLabel("Branch")).not.toContainText("Playwright Other Branch")

  await page.getByLabel("Tìm trong Catalog").fill("Paginated Product 001")
  await expect(page.getByText("9.007.199.254.740.993 ₫", { exact: true })).toBeVisible()
  await page.getByLabel("Tìm trong Catalog").fill(fixture.last_product_name)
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

test("unassigned Staff receives no inferred POS Branch", async ({ page }) => {
  const fixture = seedCatalogFixture()
  await signInAs(page, fixture, fixture.unassigned_username)

  await page.getByRole("link", { name: "POS", exact: true }).click()
  await expect(page.getByText("Không tìm thấy Branch POS được ủy quyền.")).toBeVisible()
  await expect(page.getByLabel("Branch")).toHaveCount(0)
})
