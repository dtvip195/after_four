import { expect, test } from "@playwright/test"
import { messages } from "@after-four/contracts"

import { freshRootTotp, seedBranchReadiness, seedPlatformFixture, totpCode } from "./platform-administration-test-support"

const disposableDatabaseMode = process.env.AFTER_FOUR_TEST_DATABASE_MODE
const disposableE2E = process.env.PLATFORM_ADMIN_E2E === "1" && ["runner", "ci"].includes(disposableDatabaseMode ?? "")
test.skip(!disposableE2E, "Run only through backend/script/run_disposable_tests with PLATFORM_ADMIN_E2E=1")
test.describe.configure({ retries: 0 })

const rootAccount = "after-four-root-e2e"
const rootPin = "86420975"
const brandSlug = "e2e-platform-brand"
const ownerId = "owner.e2e"
const ownerEmail = "owner.e2e@example.test"
const ownerPassword = "E2E Owner password 2026!"
const secondOwnerId = "owner.e2e.second"
const secondOwnerEmail = "owner.e2e.second@example.test"
const workforcePassword = "E2E workforce password 2026!"

async function acceptRootStepUp(page: import("@playwright/test").Page) {
  const code = freshRootTotp()
  page.once("dialog", async (dialog) => {
    expect(dialog.type()).toBe("prompt")
    await dialog.accept(code)
  })
}

test("Root, Owner, and workforce complete the Brand/Branch Permission Profile journey", async ({ page }) => {
  test.setTimeout(300_000)
  const fixture = seedPlatformFixture()

  await page.goto("/platform/bootstrap")
  await page.getByLabel("Server-issued bootstrap token").fill(fixture.bootstrap_token)
  await page.getByLabel("Root Account").fill(rootAccount)
  await page.getByLabel("Root PIN", { exact: true }).fill(rootPin)
  await page.getByLabel("Confirm Root PIN").fill(rootPin)
  await page.getByRole("button", { name: "Create PIN and recovery credentials" }).click()
  await expect(page.getByText("Store both credentials offline now")).toBeVisible()

  const displayedSecrets = await page.locator("code").allTextContents()
  expect(displayedSecrets.filter((value) => value.startsWith("AF-PR-"))).toHaveLength(1)
  expect(displayedSecrets.filter((value) => value.startsWith("AF-TR-"))).toHaveLength(1)
  const pinResetKey = displayedSecrets.find((value) => value.startsWith("AF-PR-"))
  const totpRecoveryKey = displayedSecrets.find((value) => value.startsWith("AF-TR-"))
  const enrollmentSecret = displayedSecrets.find((value) => !value.startsWith("AF-") && value.length >= 16)
  if (!pinResetKey || !totpRecoveryKey || !enrollmentSecret) {
    throw new Error("Root bootstrap credentials were not displayed")
  }
  await page.getByLabel(/I saved the PIN Reset Key/).check()
  await page.getByLabel("Confirm with the current six-digit code").fill(totpCode(enrollmentSecret))
  await page.getByRole("button", { name: "Confirm authenticator and activate Root" }).click()
  await expect(page.getByText(messages.platform_root.success.activated, { exact: true })).toBeVisible()

  await page.goto("/platform/sign-in")
  await page.getByLabel("Root Account").fill(rootAccount)
  await page.getByLabel("Root PIN").fill(rootPin)
  await page.getByLabel("Google Authenticator code").fill(freshRootTotp())
  await page.getByRole("button", { name: "Sign in to Platform Root" }).click()
  await expect(page).toHaveURL(/\/platform\/administration\/overview$/)

  await page.getByRole("link", { name: "Owners" }).click()
  const createOwner = page.getByRole("button", { name: "Create Owner with TOTP step-up" })
  await expect(createOwner).toBeEnabled()
  await createOwner.click()
  await expect(page.getByRole("alert")).toContainText(messages.owner.errors.id_required)
  await expect(page.locator("#field-owner-name-error")).toHaveText(messages.owner.errors.name_required)
  await expect(page.locator("#field-owner-email-error")).toHaveText(messages.owner.errors.owner_email_required)

  await page.getByLabel("Owner ID").fill("??")
  await page.getByLabel("Owner email").fill("not-an-email")
  await page.getByLabel("Initial password").fill("short")
  await page.getByLabel("Confirm password").fill("different")
  await createOwner.click()
  await expect(page.locator("#field-owner-id-error")).toHaveText(messages.owner.errors.id_invalid)
  await expect(page.locator("#field-owner-email-error")).toHaveText(messages.owner.errors.owner_email_invalid)
  await expect(page.locator("#field-initial-password-error")).toHaveText(messages.owner.errors.password_invalid)
  await expect(page.locator("#field-confirm-password-error")).toHaveText(messages.owner.errors.password_confirmation_mismatch)

  await page.getByLabel("Owner ID").fill(ownerId)
  await page.getByLabel("Owner name").fill("E2E Equal Owner")
  await page.getByLabel("Owner email").fill(ownerEmail)
  await page.getByLabel("Initial password").fill(ownerPassword)
  await page.getByLabel("Confirm password").fill(ownerPassword)
  page.once("dialog", (dialog) => void dialog.accept("000000"))
  await createOwner.click()
  await expect(page.getByRole("alert")).toContainText(messages.platform_root.errors.totp_invalid)
  await expect(page.getByLabel("Owner ID")).toHaveValue(ownerId)
  await expect(createOwner).toBeEnabled()

  let ownerCreateRequests = 0
  let releaseOwnerCreation: (() => void) | undefined
  await page.route("**/api/v1/platform/administration/owners", async (route) => {
    if (route.request().method() === "POST") {
      ownerCreateRequests += 1
      await new Promise<void>((resolve) => { releaseOwnerCreation = resolve })
    }
    await route.continue()
  })
  await acceptRootStepUp(page)
  await createOwner.click()
  await expect.poll(() => ownerCreateRequests).toBe(1)
  await expect(createOwner).toBeDisabled()
  await createOwner.evaluate((element) => {
    element.click()
    element.click()
  })
  expect(ownerCreateRequests).toBe(1)
  releaseOwnerCreation?.()
  await expect(page.getByRole("alert").filter({ hasText: messages.owner.success.created })).toBeVisible()
  await page.unroute("**/api/v1/platform/administration/owners")

  await page.getByLabel("Owner ID").fill(ownerId)
  await page.getByLabel("Owner name").fill("Duplicate E2E Owner")
  await page.getByLabel("Owner email").fill("owner.duplicate@example.test")
  await page.getByLabel("Initial password").fill(ownerPassword)
  await page.getByLabel("Confirm password").fill(ownerPassword)
  await acceptRootStepUp(page)
  await createOwner.click()
  await expect(page.locator("#field-owner-id-error")).toHaveText(messages.owner.errors.id_taken)
  await expect(page.getByText(ownerId, { exact: true })).toHaveCount(1)
  await expect(createOwner).toBeEnabled()

  await page.getByRole("link", { name: "Brands" }).click()
  await page.getByLabel("Brand name").fill("E2E Platform Brand")
  await page.getByLabel("Brand ID / slug").fill(brandSlug)
  await acceptRootStepUp(page)
  await page.getByRole("button", { name: "Create Brand with TOTP step-up" }).click()
  await expect(page.getByRole("alert").filter({ hasText: messages.brand.success.created })).toBeVisible()
  const brandDetail = page.getByText("Brand Detail → Owner assignment invitation", { exact: true })
    .locator("xpath=ancestor::*[@data-slot='card']")
  await expect(brandDetail.getByText("E2E Platform Brand", { exact: true })).toBeVisible()

  await page.getByLabel("Existing unassigned Owner").selectOption({ label: `E2E Equal Owner · ${ownerId}` })
  await acceptRootStepUp(page)
  await page.getByRole("button", { name: "Invite Owner to Brand" }).click()
  await expect(page.getByRole("alert").filter({ hasText: messages.owner.success.admission_invitation_issued })).toBeVisible()
  const invitationToken = await page.getByTestId("owner-assignment-invitation-token").textContent()
  if (!invitationToken) throw new Error("Owner assignment invitation token was not shown")

  await page.goto(`/owner/invitation#token=${encodeURIComponent(invitationToken)}`)
  await page.getByLabel("Owner ID").fill(ownerId)
  await page.getByLabel("Password", { exact: true }).fill(ownerPassword)
  await page.getByLabel("Confirm password").fill(ownerPassword)
  await page.getByRole("button", { name: "Accept Owner appointment" }).click()
  await expect(page.getByText(messages.owner.success.appointment_activated, { exact: true })).toBeVisible()

  await page.goto("/platform/administration/owners")
  await page.getByLabel("Owner ID").fill(secondOwnerId)
  await page.getByLabel("Owner name").fill("E2E Second Equal Owner")
  await page.getByLabel("Owner email").fill(secondOwnerEmail)
  await page.getByLabel("Initial password").fill(ownerPassword)
  await page.getByLabel("Confirm password").fill(ownerPassword)
  await acceptRootStepUp(page)
  await page.getByRole("button", { name: "Create Owner with TOTP step-up" }).click()
  await expect(page.getByRole("alert").filter({ hasText: messages.owner.success.created })).toBeVisible()

  await page.getByRole("link", { name: "Brands" }).click()
  await page.getByLabel("Existing unassigned Owner").selectOption({
    label: `E2E Second Equal Owner · ${secondOwnerId}`,
  })
  await acceptRootStepUp(page)
  await page.getByRole("button", { name: "Invite Owner to Brand" }).click()
  await expect(page.getByRole("alert").filter({
    hasText: messages.owner.success.admission_invitation_issued,
  })).toBeVisible()
  const secondInvitationToken = await page.getByTestId("owner-assignment-invitation-token").textContent()
  if (!secondInvitationToken) throw new Error("Second Owner assignment invitation token was not shown")

  await page.goto(`/owner/invitation#token=${encodeURIComponent(secondInvitationToken)}`)
  await page.getByLabel("Owner ID").fill(secondOwnerId)
  await page.getByLabel("Password", { exact: true }).fill(ownerPassword)
  await page.getByLabel("Confirm password").fill(ownerPassword)
  await page.getByRole("button", { name: "Accept Owner appointment" }).click()
  await expect(page.getByText(messages.owner.success.appointment_activated, { exact: true })).toBeVisible()

  await page.goto("/owner/sign-in")
  await page.getByLabel("Brand ID").fill(brandSlug)
  await page.getByLabel("Owner ID").fill(ownerId)
  await page.getByLabel("Password").fill(ownerPassword)
  const ownerSignInResponse = page.waitForResponse((response) =>
    response.url().endsWith("/api/v1/owner/authentication/verification")
  )
  await page.getByRole("button", { name: "Sign in" }).click()
  const signInResponse = await ownerSignInResponse
  expect(signInResponse.status(), await signInResponse.text()).toBe(201)
  await expect(page).toHaveURL(/\/owner\/dashboard$/)
  await expect(page.getByText("Owner Dashboard", { exact: true })).toBeVisible()

  await page.context().clearCookies({ name: "after_four_platform_root" })
  const ownerRootImpersonationStatus = await page.evaluate(async () => {
    const response = await fetch("/api/v1/platform/administration/owners", {
      method: "POST",
      credentials: "include",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        owner_id: "owner.e2e.forbidden",
        owner_name: "Forbidden Owner",
        email: "owner.e2e.forbidden@example.test",
        password: "E2E Owner password 2026!",
        password_confirmation: "E2E Owner password 2026!",
      }),
    })
    return response.status
  })
  expect(ownerRootImpersonationStatus).toBe(401)

  await page.getByRole("link", { name: "Open administration" }).click()
  await expect(page).toHaveURL(/\/owner\/administration$/)

  await page.getByLabel("Branch name").fill("E2E Branch")
  await page.getByLabel("IANA timezone").fill("Asia/Tokyo")
  await page.getByRole("button", { name: "Create Branch" }).click()
  await expect(page.getByRole("alert").filter({ hasText: messages.branch.success.created })).toBeVisible()

  await page.getByLabel("Account ID").fill("manager.e2e")
  await page.getByLabel("Account name").fill("E2E Manager")
  await page.getByLabel("Classification").selectOption("manager")
  await page.getByLabel("Password", { exact: true }).fill(workforcePassword)
  await page.getByLabel("Confirm password").fill(workforcePassword)
  await page.getByRole("button", { name: "Create account" }).click()
  await expect(page.getByRole("alert").filter({ hasText: messages.workforce.success.account_created })).toBeVisible()

  await page.getByRole("link", { name: "Permission Settings" }).click()
  await page.getByLabel("Profile name").fill("E2E Branch Manager")
  await page.getByLabel("Description").fill("Manager onboarding access at the assigned Branch")
  await page.getByText("pos.catalog.menu.read", { exact: true }).click()
  await page.getByText("pos.orders.read", { exact: true }).click()
  await page.getByRole("button", { name: "Create draft" }).click()
  await expect(page.getByRole("alert").filter({ hasText: messages.permissions.success.draft_created })).toBeVisible()
  await page.getByRole("button", { name: "Publish" }).click()
  await expect(page.getByRole("alert").filter({ hasText: messages.permissions.success.revision_published })).toBeVisible()

  await page.getByLabel("Account").selectOption({ label: "E2E Manager" })
  await page.getByLabel("Branch", { exact: true }).selectOption({ label: "E2E Branch" })
  await page.getByLabel("Published profile").selectOption({ label: "E2E Branch Manager" })
  await page.getByRole("button", { name: "Assign account" }).click()
  await expect(page.getByRole("alert").filter({ hasText: messages.permissions.success.account_assigned })).toBeVisible()

  seedBranchReadiness(brandSlug, "E2E Branch")
  await page.goto("/owner/growth")
  await expect(page.getByText("manager assigned", { exact: true })).toBeVisible()
  page.once("dialog", (dialog) => void dialog.accept(ownerPassword))
  await page.getByRole("button", { name: "Verify & save" }).click()
  await expect(page.getByRole("alert").filter({ hasText: messages.brand.success.branch_settings_verified })).toBeVisible()
  page.once("dialog", (dialog) => void dialog.accept(ownerPassword))
  await page.getByRole("button", { name: "Activate" }).click()
  await expect(page.getByRole("alert").filter({ hasText: messages.brand.success.branch_activated })).toBeVisible()

  await page.goto("/sign-in")
  await page.getByLabel("Brand ID").fill(brandSlug)
  await page.getByLabel("Tên đăng nhập").fill("manager.e2e")
  await page.getByLabel("Mật khẩu").fill(workforcePassword)
  await page.getByRole("button", { name: "Đăng nhập" }).click()
  await expect(page).toHaveURL(/\/menu$/)
  await expect(page.getByText("E2E Branch", { exact: true }).first()).toBeVisible()

  const workforceRootImpersonationStatus = await page.evaluate(async () => {
    const response = await fetch("/api/v1/platform/administration/owners", {
      method: "POST",
      credentials: "include",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        owner_id: "owner.e2e.workforce-forbidden",
        owner_name: "Workforce Forbidden Owner",
        email: "owner.e2e.workforce-forbidden@example.test",
        password: "E2E Owner password 2026!",
        password_confirmation: "E2E Owner password 2026!",
      }),
    })
    return response.status
  })
  expect(workforceRootImpersonationStatus).toBe(401)

  await page.goto("/platform/recovery?mode=totp")
  await page.getByLabel("Root Account").fill(rootAccount)
  await page.getByLabel("TOTP Recovery Key").fill(pinResetKey)
  await page.getByRole("button", { name: "Continue to authenticator enrollment" }).click()
  await expect(page.getByRole("alert").filter({
    hasText: messages.platform_root.errors.root_recovery_failed_title,
  })).toBeVisible()

  await page.getByLabel("TOTP Recovery Key").fill(totpRecoveryKey)
  await page.getByRole("button", { name: "Continue to authenticator enrollment" }).click()
  await expect(page.getByText("Enroll the replacement authenticator", { exact: true })).toBeVisible()
  const replacementSecret = await page.locator("code").textContent()
  if (!replacementSecret) throw new Error("Replacement TOTP secret was not shown")

  const recoveryConfirmationRequest = page.waitForRequest((request) =>
    request.url().endsWith("/api/v1/platform/root/recovery/totp/confirmation")
      && request.method() === "POST"
  )
  await page.getByLabel("Confirm the replacement with its current code").fill(totpCode(replacementSecret))
  await page.getByRole("button", { name: "Replace authenticator and revoke Root sessions" }).click()
  const confirmationRequest = await recoveryConfirmationRequest
  const confirmationPayload = confirmationRequest.postDataJSON()
  await expect(page.getByText(messages.platform_root.success.totp_recovered, { exact: true })).toBeVisible()

  const replayAndRevocation = await page.evaluate(async (payload) => {
    const replay = await fetch("/api/v1/platform/root/recovery/totp/confirmation", {
      method: "POST",
      credentials: "include",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify(payload),
    })
    const session = await fetch("/api/v1/platform/root/session", { credentials: "include" })
    return { replayStatus: replay.status, sessionStatus: session.status }
  }, confirmationPayload)
  expect(replayAndRevocation.replayStatus).toBe(401)
  expect(replayAndRevocation.sessionStatus).toBe(401)

  await page.goto("/platform/recovery?mode=totp")
  await page.getByLabel("Root Account").fill(rootAccount)
  await page.getByLabel("TOTP Recovery Key").fill(totpRecoveryKey)
  await page.getByRole("button", { name: "Continue to authenticator enrollment" }).click()
  await expect(page.getByText("Enroll the replacement authenticator", { exact: true })).toBeVisible()

  const nextTotpStepDelay = 30_000 - (Date.now() % 30_000) + 1_000
  await page.waitForTimeout(nextTotpStepDelay)
  await page.goto("/platform/sign-in")
  await page.getByLabel("Root Account").fill(rootAccount)
  await page.getByLabel("Root PIN").fill(rootPin)
  await page.getByLabel("Google Authenticator code").fill(totpCode(enrollmentSecret))
  await page.getByRole("button", { name: "Sign in to Platform Root" }).click()
  await expect(page.getByRole("alert")).toBeVisible()

  await page.getByLabel("Google Authenticator code").fill(totpCode(replacementSecret))
  await page.getByRole("button", { name: "Sign in to Platform Root" }).click()
  await expect(page).toHaveURL(/\/platform\/administration\/overview$/)

  await page.goto("/platform/administration/audit")
  await expect(page.getByText("platform.root.totp_recovery.completed", { exact: false })).toBeVisible()
})
