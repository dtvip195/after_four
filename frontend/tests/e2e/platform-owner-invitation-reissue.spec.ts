import { expect, test } from "@playwright/test"

const rootId = "00000000-0000-4000-8000-000000000001"
const brandId = "00000000-0000-4000-8000-000000000002"
const ownerId = "00000000-0000-4000-8000-000000000003"
const invitationId = "00000000-0000-4000-8000-000000000004"
const replacementToken = "replacement-token-visible-once"

test("reissues an eligible Owner invitation and keeps the replacement token in memory only", async ({ page, context }) => {
  await context.grantPermissions(["clipboard-read", "clipboard-write"])
  let releaseReissue: (() => void) | undefined
  const reissueGate = new Promise<void>((resolve) => { releaseReissue = resolve })
  let reissueRequests = 0
  let ownerReads = 0

  await page.addInitScript(() => {
    sessionStorage.setItem("after-four.platform-root-csrf-token", "csrf")
    class MockPublicKeyCredential {
      static parseRequestOptionsFromJSON(options: PublicKeyCredentialRequestOptionsJSON) {
        return options as unknown as PublicKeyCredentialRequestOptions
      }
      toJSON() { return { id: "root-key", type: "public-key", response: { signature: "verified" } } }
    }
    Object.defineProperty(window, "PublicKeyCredential", { value: MockPublicKeyCredential })
    Object.defineProperty(navigator, "credentials", { value: { get: async () => new MockPublicKeyCredential() } })
  })

  await page.route("**/api/v1/**", async (route) => {
    const path = new URL(route.request().url()).pathname
    if (path === "/api/v1/platform/root/session") return route.fulfill({ json: { session: { root_identity_id: rootId } } })
    if (path === "/api/v1/owner/session" || path === "/api/v1/auth/session") return route.fulfill({ status: 401, json: { error: { code: "authentication_required" } } })
    if (path === "/api/v1/platform/administration/brands") return route.fulfill({ json: { data: { brands: [{ id: brandId, name: "After four", status: "active" }] } } })
    if (path === "/api/v1/platform/administration/owners") {
      ownerReads += 1
      return route.fulfill({ json: { data: { owners: [{
        id: "membership-1", brand_id: brandId, status: "invited", generation: 1,
        governance_policy_version: "qualified-majority-v2",
        owner_identity: { id: ownerId, email: "owner@example.test", display_name: "Owner", status: "invited" },
        invitation: { id: invitationId, brand_id: brandId, owner_identity_id: ownerId, email: "owner@example.test", status: "pending", token_generation: 1, expires_at: "2099-12-10T03:59:40Z", reissue_eligible: true },
      }, {
        id: "membership-2", brand_id: brandId, status: "active", generation: 1,
        owner_identity: { id: "other-owner", email: "active@example.test", display_name: "Active Owner", status: "active" },
      }], proposals: [] } } })
    }
    if (path === "/api/v1/platform/root/step-up/options") return route.fulfill({ json: { ceremony_id: "step-up", public_key: { challenge: "challenge" } } })
    if (path === "/api/v1/platform/root/step-up/verification") return route.fulfill({ json: {} })
    if (path === `/api/v1/platform/administration/owner-invitations/${invitationId}/token-reissue`) {
      reissueRequests += 1
      expect(route.request().postDataJSON()).toEqual({ brand_id: brandId, owner_identity_id: ownerId, reason: "Original token was not retained" })
      await reissueGate
      return route.fulfill({ json: { data: { invitation: { id: invitationId, email: "owner@example.test", expires_at: "2099-12-10T03:59:40Z", token_generation: 2 }, delivery_token: replacementToken } } })
    }
    return route.fulfill({ status: 404, json: { error: { code: "not_found" } } })
  })

  await page.goto("/platform/administration/owners")
  await expect(page.getByRole("button", { name: "Reissue token" })).toHaveCount(1)
  await page.getByRole("button", { name: "Reissue token" }).click()
  const dialog = page.getByRole("alertdialog")
  await expect(dialog).toContainText("owner@example.test")
  await expect(dialog).toContainText("After four")
  await dialog.getByLabel("Reason").fill("Original token was not retained")
  await dialog.getByRole("button", { name: "Verify & reissue" }).click()
  await expect(page.getByRole("button", { name: "Reissue token" })).toBeDisabled()
  releaseReissue?.()

  const notice = page.getByRole("alert").filter({ hasText: "shown once" })
  await expect(notice).toContainText(replacementToken)
  await expect(notice).toContainText("owner@example.test")
  await notice.getByRole("button", { name: "Copy token" }).click()
  await expect(notice.getByRole("button", { name: "Copied" })).toBeVisible()
  expect(await page.evaluate(() => navigator.clipboard.readText())).toBe(replacementToken)
  expect(await page.evaluate(() => Object.values({ ...localStorage, ...sessionStorage }).includes("replacement-token-visible-once"))).toBe(false)
  expect(reissueRequests).toBe(1)
  expect(ownerReads).toBeGreaterThan(1)

  await page.goto("/platform/administration/brands")
  await expect(page.getByText(replacementToken)).toHaveCount(0)
  await page.goto("/platform/administration/owners")
  await expect(page.getByText(replacementToken)).toHaveCount(0)
})
