import { expect, test, type Page, type Route } from "@playwright/test"

const ownerId = "00000000-0000-4000-8000-000000000001"
const brandId = "00000000-0000-4000-8000-00000000000a"

test("Owner Permissions renders canonical metadata and submits identifiers", async ({ page }) => {
  let submittedCapabilities: unknown
  await mockPermissionSettings(page, (value) => { submittedCapabilities = value })

  await page.goto("/owner/settings/permissions")

  await expect(page.getByRole("heading", { name: "POS catalogue availability" })).toBeVisible()
  await expect(page.getByText("Read availability", { exact: true })).toBeVisible()
  await expect(page.getByText("Create employee", { exact: true })).toBeVisible()
  await expect(page.getByText("Verify audit integrity", { exact: true })).toBeVisible()
  await expect(page.getByText("pos.catalog.availability.read", { exact: true })).toHaveCount(0)
  await expect(page.getByText("reports.view", { exact: true })).toHaveCount(0)

  await page.getByLabel("Profile name").fill("Canonical profile")
  await page.getByLabel("Description").fill("Canonical metadata submission")
  await page.getByLabel(/Read availability/).check()
  await page.getByRole("button", { name: "Create draft" }).click()

  await expect.poll(() => submittedCapabilities).toEqual(["pos.catalog.availability.read"])
})

test("Owner Permissions fails closed for malformed and unknown catalogue entries", async ({ page }) => {
  await mockPermissionSettings(page, () => undefined, {
    "Unknown": [
      { identifier: "unknown.permission", domain: "Different", label: "Unknown", description: "Must not render" },
      "reports.view",
    ],
  })

  await page.goto("/owner/settings/permissions")

  await expect(page.getByText("No permission capabilities are available.")).toBeVisible()
  await expect(page.getByText("Unknown", { exact: true })).toHaveCount(0)
  await expect(page.getByText("reports.view", { exact: true })).toHaveCount(0)
})

async function mockPermissionSettings(
  page: Page,
  onCreate: (value: unknown) => void,
  capabilities: Record<string, unknown> = catalogueCapabilities(),
) {
  await page.addInitScript(() => sessionStorage.setItem("after-four.owner-csrf-token", "permission-csrf"))
  await page.route("**/api/v1/**", async (route) => {
    const request = route.request()
    const path = new URL(request.url()).pathname
    if (path === "/api/v1/owner/session") return json(route, { session: { owner_identity_id: ownerId, brand_id: brandId } })
    if (path === "/api/v1/owner/settings/permissions/catalogue") return json(route, {
      capabilities,
      report_categories: ["sales"],
      period_scopes: ["daily"],
      branch_scopes: ["current_branch"],
    })
    if (path === "/api/v1/owner/settings/permissions/profiles" && request.method() === "POST") {
      const body = request.postDataJSON() as { capability_codes?: unknown }
      onCreate(body.capability_codes)
      return json(route, { profile: { id: "profile-one", revisions: [] } }, 201)
    }
    if (path === "/api/v1/owner/settings/permissions/profiles") return json(route, { profiles: [] })
    if (path === "/api/v1/owner/settings/permissions/directory") return json(route, { accounts: [], branches: [], published_revisions: [] })
    if (path === "/api/v1/owner/settings/permissions/assignments") return json(route, { assignments: [] })
    if (path === "/api/v1/auth/session" || path === "/api/v1/platform/root/session") return json(route, { error: { code: "authentication_required" } }, 401)
    return json(route, { error: { code: "not_found" } }, 404)
  })
}

function catalogueCapabilities() {
  return {
    "POS catalogue availability": [
      { identifier: "pos.catalog.availability.read", domain: "POS catalogue availability", label: "Read availability", description: "Read Branch availability." },
    ],
    "Workforce employees": [
      { identifier: "workforce.employee.create", domain: "Workforce employees", label: "Create employee", description: "Create a Brand employee." },
    ],
    "Brand audit evidence": [
      { identifier: "audit.brand.integrity", domain: "Brand audit evidence", label: "Verify audit integrity", description: "Verify Brand audit evidence." },
    ],
  }
}

async function json(route: Route, body: unknown, status = 200) {
  await route.fulfill({ status, contentType: "application/json", body: JSON.stringify(body) })
}
