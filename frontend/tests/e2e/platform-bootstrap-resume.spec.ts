import { expect, test } from "@playwright/test"

test("Development bootstrap verifies an existing credential without registering Factor 5", async ({ page }) => {
  await page.setViewportSize({ width: 375, height: 812 })
  let statusRequests = 0
  let registrationRequests = 0
  let assertionVerifications = 0
  await page.addInitScript(() => {
    class MockPublicKeyCredential {
      static parseRequestOptionsFromJSON(options: PublicKeyCredentialRequestOptionsJSON) {
        return options as unknown as PublicKeyCredentialRequestOptions
      }

      toJSON() {
        return { id: "existing-touch-id", type: "public-key", response: { signature: "verified" } }
      }
    }
    Object.defineProperty(window, "PublicKeyCredential", { value: MockPublicKeyCredential })
    Object.defineProperty(navigator, "credentials", {
      value: { get: async () => new MockPublicKeyCredential() },
    })
  })
  await page.route("**/api/v1/platform/root/bootstrap/status", async (route) => {
    statusRequests += 1
    expect(route.request().postDataJSON()).toEqual({ token: "resume-token" })
    await route.fulfill({
      contentType: "application/json",
      body: JSON.stringify({
        root_identity_id: "911048c7-722c-4301-9a72-1811d8561890",
        root_status: "pending_bootstrap",
        factor_count: 4,
        next_factor_ordinal: 5,
        policy_satisfied: true,
        policy_version: "root-webauthn-dev-single-factor-v1",
        existing_credential_assertion_available: true,
        token_expires_at: "2026-12-07T01:15:00Z",
      }),
    })
  })
  await page.route("**/api/v1/platform/root/bootstrap/options", async (route) => {
    registrationRequests += 1
    await route.abort()
  })
  await page.route("**/api/v1/platform/root/bootstrap/existing-credential/options", async (route) => {
    await route.fulfill({
      contentType: "application/json",
      body: JSON.stringify({
        ceremony_id: "assertion-ceremony",
        policy_version: "root-webauthn-dev-single-factor-v1",
        public_key: { challenge: "challenge", allowCredentials: [{ id: "existing-touch-id", type: "public-key" }] },
      }),
    })
  })
  await page.route("**/api/v1/platform/root/bootstrap/existing-credential/verification", async (route) => {
    assertionVerifications += 1
    expect(route.request().postDataJSON()).toEqual({
      token: "resume-token",
      ceremony_id: "assertion-ceremony",
      credential: { id: "existing-touch-id", type: "public-key", response: { signature: "verified" } },
    })
    await route.fulfill({
      status: 201,
      contentType: "application/json",
      body: JSON.stringify({
        activated: true,
        factor_count: 4,
        policy_version: "root-webauthn-dev-single-factor-v1",
        recovery_materials: [
          { custodian_label: "offline-custodian-a", recovery_code: "code-a" },
          { custodian_label: "offline-custodian-b", recovery_code: "code-b" },
        ],
      }),
    })
  })

  await page.goto("/platform/bootstrap")
  await page.getByLabel("One-time bootstrap token").fill("resume-token")
  await page.getByRole("button", { name: "Validate bootstrap token" }).click()

  await expect(page.getByRole("status")).toContainText("4 existing authenticators are available")
  await expect(page.getByRole("button", { name: "Verify an existing authenticator" })).toBeEnabled()

  await page.getByRole("button", { name: "Verify an existing authenticator" }).click()
  await expect(page.getByRole("alert")).toContainText("Root activated — separate these codes now")
  await expect(page.getByText("code-a")).toBeVisible()
  await expect(page.getByText("code-b")).toBeVisible()
  expect(await page.evaluate(() => document.documentElement.scrollWidth <= window.innerWidth)).toBe(true)
  expect(statusRequests).toBe(1)
  expect(registrationRequests).toBe(0)
  expect(assertionVerifications).toBe(1)
})
