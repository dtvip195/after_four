import { expect, test } from "@playwright/test"

const ownerId = "00000000-0000-4000-8000-000000000001"
const brandAId = "00000000-0000-4000-8000-00000000000a"
const brandBId = "00000000-0000-4000-8000-00000000000b"

test("a late Brand response cannot replace the newly selected Owner scope", async ({ page }) => {
  await page.route("**/api/v1/**", async (route) => {
    const url = new URL(route.request().url())
    const path = url.pathname
    if (path === "/api/v1/owner/session") {
      await route.fulfill({ json: { session: { owner_identity_id: ownerId } } })
      return
    }
    if (path === "/api/v1/platform/root/session" || path === "/api/v1/auth/session") {
      await route.fulfill({ status: 401, json: { error: { code: "authentication_required" } } })
      return
    }
    if (path === "/api/v1/owner/notifications") {
      await route.fulfill({ json: {
        data: { notifications: [], unread_count: 0 },
        meta: { page: 1, per_page: 20, total_count: 0, total_pages: 0 },
      } })
      return
    }
    if (path === "/api/v1/owner/administration/dashboard") {
      await route.fulfill({ json: { data: {
        owner: { id: ownerId, display_name: "Owner", email: "owner@example.test" },
        memberships: [
          { id: "membership-a", status: "active", brand: { id: brandAId, name: "Brand A", slug: "brand-a", status: "active" } },
          { id: "membership-b", status: "active", brand: { id: brandBId, name: "Brand B", slug: "brand-b", status: "active" } },
        ],
        owner_memberships: [
          { id: "membership-a", brand_id: brandAId, owner_identity_id: ownerId, display_name: "Owner", email: "owner@example.test", status: "active" },
          { id: "membership-b", brand_id: brandBId, owner_identity_id: ownerId, display_name: "Owner", email: "owner@example.test", status: "active" },
        ],
        credentials: [], counts: {},
      } } })
      return
    }
    if (path.startsWith("/api/v1/owner/administration/")) {
      const brandId = url.searchParams.get("brand_id")
      const endpoint = path.split("/").at(-1)
      if (endpoint === "organizations" && route.request().method() === "POST") {
        await new Promise((resolve) => setTimeout(resolve, 500))
        await route.fulfill({ json: { data: {
          organization: { id: "created-on-a", brand_id: brandAId, name: "Created on A", status: "active" },
        } } })
        return
      }
      if (endpoint === "organizations") {
        if (brandId === brandAId) await new Promise((resolve) => setTimeout(resolve, 600))
        const name = brandId === brandAId ? "Delayed Organization A" : "Current Organization B"
        await route.fulfill({ json: { data: { organizations: [
          { id: `organization-${brandId}`, brand_id: brandId, name, status: "active" },
        ] } } })
        return
      }
      const data = endpoint === "branches" ? { branches: [] }
        : endpoint === "workforce" ? { identities: [], invitations: [], delegations: [] }
          : endpoint === "governance-proposals" ? { proposals: [] }
            : { grants: [] }
      await route.fulfill({ json: { data } })
      return
    }
    await route.fulfill({ status: 404, json: { error: { code: "not_found" } } })
  })

  await page.goto("/owner/administration")
  const brandCard = page.getByText("Brand scope", { exact: true })
    .locator("xpath=ancestor::*[@data-slot='card']")
  const selector = brandCard.locator("select")
  const organizationsCard = page.getByText("Organizations", { exact: true })
    .locator("xpath=ancestor::*[@data-slot='card']")
  await expect(selector).toHaveValue(brandAId)
  await selector.selectOption(brandBId)

  await expect(organizationsCard.getByText("Current Organization B", { exact: true })).toBeVisible()
  await page.waitForTimeout(750)
  await expect(selector).toHaveValue(brandBId)
  await expect(organizationsCard.getByText("Current Organization B", { exact: true })).toBeVisible()
  await expect(organizationsCard.getByText("Delayed Organization A", { exact: true })).toHaveCount(0)

  await page.evaluate(() => sessionStorage.setItem("after-four.owner-csrf-token", "test-csrf"))
  await selector.selectOption(brandAId)
  await expect(organizationsCard.getByText("Delayed Organization A", { exact: true })).toBeVisible()
  await page.getByLabel("Branch name").fill("Unsubmitted Branch")
  await page.getByLabel("IANA timezone").fill("Asia/Tokyo")
  await page.getByLabel("Username", { exact: true }).fill("unsubmitted-staff")
  await page.getByLabel("Role").selectOption("branch_manager")
  await page.getByLabel("New Owner email").fill("unsubmitted-owner@example.test")
  await expect(page.getByLabel("Organization name")).toHaveValue("")
  await expect(page.getByLabel("Branch name")).toHaveValue("Unsubmitted Branch")
  await expect(page.getByLabel("IANA timezone")).toHaveValue("Asia/Tokyo")
  await expect(page.getByLabel("Username", { exact: true })).toHaveValue("unsubmitted-staff")
  await expect(page.getByLabel("Role")).toHaveValue("branch_manager")
  await expect(page.getByLabel("New Owner email")).toHaveValue("unsubmitted-owner@example.test")

  await page.getByLabel("Organization name").fill("Created on A")
  await page.getByRole("button", { name: "Create", exact: true }).first().click()
  await selector.selectOption(brandBId)
  await expect(organizationsCard.getByText("Current Organization B", { exact: true })).toBeVisible()
  await expect(page.getByRole("alert").filter({ hasText: "Organization created" })).toBeVisible()
  await expect(selector).toHaveValue(brandBId)
  await expect(organizationsCard.getByText("Delayed Organization A", { exact: true })).toHaveCount(0)

  for (const viewport of [{ width: 390, height: 844 }, { width: 768, height: 1024 }]) {
    await page.setViewportSize(viewport)
    const dimensions = await page.evaluate(() => ({
      clientWidth: document.documentElement.clientWidth,
      scrollWidth: document.documentElement.scrollWidth,
    }))
    expect(dimensions.scrollWidth, `Owner Administration overflows at ${viewport.width}px`)
      .toBeLessThanOrEqual(dimensions.clientWidth + 1)
  }
})
