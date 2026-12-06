import { expect, test } from "@playwright/test"

const rootId = "00000000-0000-4000-8000-000000000001"
const brandAId = "00000000-0000-4000-8000-00000000000a"
const brandBId = "00000000-0000-4000-8000-00000000000b"
const organizationAId = "00000000-0000-4000-8000-00000000001a"
const organizationBId = "00000000-0000-4000-8000-00000000001b"

test("Branch creation always pairs the selected Brand with its own Organization", async ({ page }) => {
  await page.route("**/api/v1/**", async (route) => {
    const path = new URL(route.request().url()).pathname
    if (path === "/api/v1/platform/root/session") {
      await route.fulfill({ json: { session: { root_identity_id: rootId } } })
      return
    }
    if (path === "/api/v1/owner/session" || path === "/api/v1/auth/session") {
      await route.fulfill({ status: 401, json: { error: { code: "authentication_required" } } })
      return
    }
    if (path === "/api/v1/platform/administration/brands") {
      await route.fulfill({ json: { data: { brands: [
        { id: brandAId, name: "Brand A", status: "active" },
        { id: brandBId, name: "Brand B", status: "active" },
      ] } } })
      return
    }
    if (path === "/api/v1/platform/administration/organizations") {
      await route.fulfill({ json: { data: { organizations: [
        { id: organizationBId, brand_id: brandBId, name: "Organization B", status: "active" },
        { id: organizationAId, brand_id: brandAId, name: "Organization A", status: "active" },
      ] } } })
      return
    }
    if (path === "/api/v1/platform/administration/branches") {
      await route.fulfill({ json: { data: { branches: [] } } })
      return
    }
    await route.fulfill({ status: 404, json: { error: { code: "not_found" } } })
  })

  await page.goto("/platform/administration/organizations")
  const brand = page.getByLabel("Brand", { exact: true }).last()
  const organization = page.getByLabel("Organization", { exact: true })

  await expect(brand).toHaveValue(brandAId)
  await expect(organization).toHaveValue(organizationAId)
  await brand.selectOption(brandBId)
  await expect(organization).toHaveValue(organizationBId)
  await brand.selectOption(brandAId)
  await expect(organization).toHaveValue(organizationAId)
})
