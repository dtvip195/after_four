import { expect, test } from "@playwright/test"
import { messages } from "@after-four/contracts"

test("authentication and Root ceremonies reject malformed local input without mutation requests", async ({ page }) => {
  let mutationRequests = 0
  await page.route("**/api/v1/**", async (route) => {
    if (route.request().method() !== "GET") mutationRequests += 1
    await route.fulfill({ status: 401, json: { error: { code: "authentication_required" } } })
  })

  await page.goto("/platform/sign-in")
  await page.getByLabel("Root Account").fill(" xx")
  await page.getByLabel("Root PIN").fill("12345678")
  await page.getByLabel("Google Authenticator code").fill("123456")
  const rootSignIn = page.getByRole("button", { name: "Sign in to Platform Root" })
  await expect(rootSignIn).toBeEnabled()
  await rootSignIn.click()
  await expect(page.getByRole("alert").filter({ hasText: messages.common.errors.invalid_input })).toBeVisible()

  await page.goto("/platform/bootstrap")
  await page.getByLabel("Server-issued bootstrap token").fill("token")
  await page.getByLabel("Root Account").fill(" xx")
  await page.getByLabel("Root PIN", { exact: true }).fill("12345678")
  await page.getByLabel("Confirm Root PIN").fill("12345678")
  const bootstrap = page.getByRole("button", { name: "Create PIN and recovery credentials" })
  await expect(bootstrap).toBeEnabled()
  await bootstrap.click()
  await expect(page.getByRole("alert").filter({ hasText: messages.common.errors.invalid_input })).toBeVisible()

  await page.goto("/platform/recovery?mode=pin")
  await page.getByLabel("Root Account").fill("xx")
  await page.getByLabel("PIN Reset Key").fill("12345678901234567890")
  const recovery = page.getByRole("button", { name: "Continue to PIN reset" })
  await expect(recovery).toBeEnabled()
  await recovery.click()
  await expect(page.getByRole("alert").filter({ hasText: messages.common.errors.invalid_input })).toBeVisible()

  await page.goto("/owner/sign-in")
  await page.getByLabel("Brand ID").fill(" ")
  await page.getByLabel("Owner ID").fill(" ")
  await page.getByLabel("Password").fill("x")
  const ownerSignIn = page.getByRole("button", { name: "Sign in", exact: true })
  await expect(ownerSignIn).toBeEnabled()
  await ownerSignIn.click()
  await expect(page.getByRole("alert")).toContainText(messages.authentication.errors.credentials_required)

  expect(mutationRequests).toBe(0)
})

test("invitation and recovery forms explain invalid input without mutation requests", async ({ page }) => {
  let mutationRequests = 0
  await page.route("**/api/v1/**", async (route) => {
    if (route.request().method() !== "GET") mutationRequests += 1
    await route.fulfill({ status: 422, json: { error: { code: "invalid_request", message: messages.common.errors.invalid_request } } })
  })

  await page.goto("/owner/migration/webauthn/invitation")
  await page.getByLabel("Passkey label").fill(" ")
  const ownerInvitation = page.getByRole("button", { name: "Enroll passkey and accept" })
  await expect(ownerInvitation).toBeEnabled()
  await ownerInvitation.click()
  await expect(page.getByRole("alert")).toContainText(messages.owner.errors.owner_invitation_token_required)
  await expect(page.getByLabel("Invitation token")).toHaveAttribute("aria-invalid", "true")

  await page.goto("/owner/migration/webauthn/recovery")
  await page.getByLabel("Replacement factor label").fill(" ")
  const ownerRecovery = page.getByRole("button", { name: "Replace factor and recover" })
  await expect(ownerRecovery).toBeEnabled()
  await ownerRecovery.click()
  await expect(page.getByRole("alert")).toContainText(messages.owner.errors.owner_recovery_token_required)

  await page.goto("/workforce/migration/webauthn/invitation")
  const workforceInvitation = page.getByRole("button", { name: "Activate account" })
  await expect(workforceInvitation).toBeEnabled()
  await workforceInvitation.click()
  await expect(page.getByRole("alert")).toContainText(messages.workforce.errors.workforce_invitation_token_required)
  await expect(page.getByRole("alert")).toContainText(messages.workforce.errors.password_required)

  await page.goto("/workforce/migration/webauthn/recovery")
  await page.getByLabel("New password", { exact: true }).fill("too-short")
  await page.getByLabel("Confirm new password").fill("different")
  const workforceRecovery = page.getByRole("button", { name: "Replace password" })
  await expect(workforceRecovery).toBeEnabled()
  await workforceRecovery.click()
  await expect(page.getByRole("alert")).toContainText(messages.workforce.errors.workforce_recovery_token_required)
  await expect(page.getByRole("alert")).toContainText(messages.workforce.errors.password_invalid)
  await expect(page.getByRole("alert")).toContainText(messages.workforce.errors.password_confirmation_mismatch)

  expect(mutationRequests).toBe(0)
})
