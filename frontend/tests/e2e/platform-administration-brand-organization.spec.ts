import { expect, test } from "@playwright/test"

const rootId = "00000000-0000-4000-8000-000000000001"
const brandId = "00000000-0000-4000-8000-00000000000a"

test("Platform Brand administration exposes no Organization or Branch authority", async ({ page }) => {
  await page.addInitScript(() => {
    sessionStorage.setItem("after-four.platform-root-csrf-token", "csrf")
  })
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
        { id: brandId, name: "Brand A", slug: "brand-a", status: "active" },
      ] } } })
      return
    }
    if (path === `/api/v1/platform/administration/brands/${brandId}`) {
      await route.fulfill({ json: { data: {
        brand: { id: brandId, name: "Brand A", slug: "brand-a", status: "active" },
        owner_assignments: [], available_owners: [],
        historical_organizations: [], historical_memberships: [],
      } } })
      return
    }
    await route.fulfill({ status: 404, json: { error: { code: "not_found" } } })
  })

  await page.goto("/platform/administration/brands")
  await expect(page.getByText("A Brand is created without an Organization, Owner, or Branch.")).toBeVisible()
  await expect(page.getByRole("link", { name: "Organizations" })).toHaveCount(0)
  await expect(page.getByRole("button", { name: /Create Branch/ })).toHaveCount(0)
  await expect(page.getByText("Brand Detail → Owner assignment", { exact: true })).toBeVisible()
})
