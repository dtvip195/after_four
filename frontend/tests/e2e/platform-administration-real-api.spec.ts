import { expect, test } from "@playwright/test"

import {
  addAuthenticator, advanceGovernance, authorizeRootRecovery, enableVirtualWebAuthn, expireRootSessions, seedPlatformFixture,
  setAuthenticatorPresent,
} from "./platform-administration-test-support"

test.skip(process.env.PLATFORM_ADMIN_E2E !== "1", "Set PLATFORM_ADMIN_E2E=1 with a fresh disposable test database")
test.describe.configure({ retries: 0 })

function deliveryToken(text: string) {
  const match = text.match(/Delivery token \(shown once\): ([A-Za-z0-9_-]+)/)
  if (!match) throw new Error(`Delivery token was not present in the UI evidence: ${text}`)
  return match[1]
}

async function signOutBusinessSession(page: import("@playwright/test").Page) {
  const status = await page.evaluate(async () => {
    const token = sessionStorage.getItem("after-four.csrf-token")
    const response = await fetch("/api/v1/auth/session", {
      method: "DELETE",
      credentials: "include",
      headers: { "X-CSRF-Token": token ?? "" },
    })
    sessionStorage.removeItem("after-four.csrf-token")
    window.dispatchEvent(new Event("after-four:session-expired"))
    return response.status
  })
  expect(status).toBe(204)
}

test("Platform Root and equal Owner complete the real administration lifecycle", async ({ page }) => {
  test.setTimeout(300_000)
  const fixture = seedPlatformFixture()
  const cdp = await enableVirtualWebAuthn(page)

  const bootstrapPlatform = await addAuthenticator(cdp, "internal")
  await page.goto("/platform/bootstrap")
  await page.getByLabel("One-time bootstrap token").fill(fixture.bootstrap_token)
  await page.getByRole("button", { name: "Validate bootstrap token" }).click()
  await page.getByRole("button", { name: "Register factor 1" }).click()
  await expect(page.getByText(/Factor registered\. Register a distinct/)).toBeVisible()

  await cdp.send("WebAuthn.removeVirtualAuthenticator", { authenticatorId: bootstrapPlatform })
  const rootAuthenticator = await addAuthenticator(cdp, "usb")
  await page.getByRole("button", { name: "Register factor 2" }).click()
  await expect(page.getByText("Root activated — separate these codes now", { exact: true })).toBeVisible()
  const recoveryCodes = await page.locator("code").allTextContents()
  expect(recoveryCodes).toHaveLength(2)

  await page.goto("/platform/sign-in")
  await page.getByRole("button", { name: "Verify and continue" }).click()
  await expect(page).toHaveURL(/\/platform\/administration\/overview$/)

  await page.getByRole("link", { name: "Brands" }).click()
  await page.getByLabel("Brand name").fill("E2E Platform Brand")
  await page.getByLabel("URL slug").fill("e2e-platform-brand")
  await page.getByLabel("First Organization").fill("E2E Organization")
  await page.getByRole("button", { name: "Verify & submit" }).click()
  await expect(page.getByRole("alert").filter({ hasText: "Brand created" })).toBeVisible()

  await page.getByRole("link", { name: "Owners" }).click()
  await page.getByLabel("Owner name").fill("E2E Equal Owner")
  await page.getByLabel("Owner email").fill(fixture.owner_email)
  await page.getByRole("button", { name: "Verify & submit" }).click()
  const ownerInvitationAlert = await page.getByRole("alert")
    .filter({ hasText: "Delivery token" }).textContent()
  const ownerInvitationToken = deliveryToken(ownerInvitationAlert ?? "")

  await page.getByRole("link", { name: "Notifications" }).click()
  await expect(page.getByRole("heading", { name: /Notification center/ })).toBeVisible()
  await expect(page.getByText("Brand created", { exact: true })).toBeVisible()
  await expect(page.getByText("Initial Owner invitation issued", { exact: true })).toBeVisible()
  await page.getByRole("button", { name: "Mark all read" }).click()
  await expect(page.getByText(/unread$/)).toHaveCount(0)

  await page.getByRole("link", { name: "Support access" }).click()
  await page.getByLabel("Business justification").fill("E2E time-bounded diagnostic review")
  await page.getByRole("button", { name: "Verify & submit" }).click()
  await expect(page.getByRole("alert").filter({ hasText: "Support access requested" })).toBeVisible()

  await setAuthenticatorPresent(cdp, rootAuthenticator, false)
  const ownerAuthenticator = await addAuthenticator(cdp, "internal")
  await page.goto(`/owner/invitation?token=${encodeURIComponent(ownerInvitationToken)}`)
  await page.getByLabel("Passkey label").fill("E2E Owner passkey")
  await page.getByRole("button", { name: "Enroll passkey and accept" }).click()
  await expect(page.getByText("Your membership is active")).toBeVisible()

  await page.goto("/owner/sign-in")
  await page.getByLabel("Email").fill(fixture.owner_email)
  await page.getByRole("button", { name: "Continue with passkey" }).click()
  await expect(page).toHaveURL(/\/owner\/administration$/)
  await expect(page.getByRole("heading", { name: "Organizations, people, and governance" })).toBeVisible()
  await expect(page.getByText("Final active Owner · departure unavailable", { exact: true })).toBeVisible()
  await expect(page.getByRole("button", { name: "Request departure" })).toHaveCount(0)

  await page.getByLabel("New Owner email").fill("second-owner-e2e@example.test")
  await page.getByLabel("Display name").fill("Second E2E Owner")
  await page.getByLabel("Governance reason").fill("Exercise qualified-majority equal-Owner appointment")
  await page.getByRole("button", { name: "Propose", exact: true }).click()
  await expect(page.getByRole("alert").filter({ hasText: "Owner proposal recorded" })).toBeVisible()
  const governanceCard = page.getByText("Owner governance proposals", { exact: true })
    .locator("xpath=ancestor::*[@data-slot='card']")
  await expect(governanceCard).toContainText("scheduled")
  const secondOwnerAdvance = advanceGovernance("add")
  if (!secondOwnerAdvance.delivery_token) throw new Error("Scheduled Owner addition did not issue its invitation")
  const secondOwnerInvitationToken = secondOwnerAdvance.delivery_token
  await page.reload()
  await expect(governanceCard).toContainText("executed")

  await page.evaluate(async () => {
    const token = sessionStorage.getItem("after-four.owner-csrf-token")
    await fetch("/api/v1/owner/session", {
      method: "DELETE", credentials: "include", headers: { "X-Owner-CSRF-Token": token ?? "" },
    })
    sessionStorage.removeItem("after-four.owner-csrf-token")
    window.dispatchEvent(new Event("after-four:owner-session-expired"))
  })
  await setAuthenticatorPresent(cdp, ownerAuthenticator, false)
  const secondOwnerAuthenticator = await addAuthenticator(cdp, "usb")
  await page.goto(`/owner/invitation?token=${encodeURIComponent(secondOwnerInvitationToken)}`)
  await page.getByLabel("Passkey label").fill("Second E2E Owner passkey")
  await page.getByRole("button", { name: "Enroll passkey and accept" }).click()
  await expect(page.getByText("Your membership is active")).toBeVisible()

  await page.goto("/owner/sign-in")
  await page.getByLabel("Email").fill("second-owner-e2e@example.test")
  await page.getByRole("button", { name: "Continue with passkey" }).click()
  await expect(page).toHaveURL(/\/owner\/administration$/)
  await expect(page.getByRole("heading", { name: "Organizations, people, and governance" })).toBeVisible()

  const supportCard = page.getByText("Controlled support requests", { exact: true })
    .locator("xpath=ancestor::*[@data-slot='card']")
  await supportCard.getByRole("button", { name: "Approve", exact: true }).click()
  await expect(page.getByRole("alert").filter({ hasText: "Support request approved" })).toBeVisible()

  const organizationName = page.locator("#organization-name")
  const organizationCard = organizationName.locator("xpath=ancestor::*[@data-slot='card']")
  await organizationName.fill("E2E Owner Organization")
  await organizationCard.getByRole("button", { name: "Create", exact: true }).click()
  await expect(page.getByRole("alert").filter({ hasText: "Organization created" })).toBeVisible()

  const branchName = page.getByLabel("Branch name")
  const branchCard = branchName.locator("xpath=ancestor::*[@data-slot='card']")
  await branchCard.getByLabel("Organization").selectOption({ label: "E2E Owner Organization" })
  const workforceOrganizationId = await branchCard.getByLabel("Organization").inputValue()
  await branchName.fill("E2E Delegated Branch")
  await branchCard.getByLabel("IANA timezone").fill("Asia/Tokyo")
  await branchCard.getByRole("button", { name: "Create suspended Branch", exact: true }).click()
  await expect(page.getByRole("alert").filter({ hasText: "Branch created" })).toBeVisible()

  const ownerBusinessAccessCard = page.getByText("Activate my business access", { exact: true })
    .locator("xpath=ancestor::*[@data-slot='card']")
  await ownerBusinessAccessCard.getByLabel("Initial Branch").selectOption({ label: "E2E Delegated Branch" })
  await ownerBusinessAccessCard.getByLabel("Business username").fill("owner-business-e2e")
  await ownerBusinessAccessCard.getByRole("button", { name: "Verify & create access invitation" }).click()
  const ownerBusinessInvitationAlert = await page.getByRole("alert")
    .filter({ hasText: "Delivery token" }).textContent()
  const ownerBusinessInvitationToken = deliveryToken(ownerBusinessInvitationAlert ?? "")

  const ownerBusinessPassword = "E2E Owner business password 2026!"
  await page.goto(`/workforce/invitation?token=${encodeURIComponent(ownerBusinessInvitationToken)}`)
  await page.getByLabel("Password", { exact: true }).fill(ownerBusinessPassword)
  await page.getByLabel("Confirm password").fill(ownerBusinessPassword)
  await page.getByRole("button", { name: "Activate account" }).click()
  await expect(page.getByText("Account activated")).toBeVisible()
  await page.goto("/sign-in")
  await page.getByLabel("Organization ID").fill(workforceOrganizationId)
  await page.getByLabel("Tên đăng nhập").fill("owner-business-e2e")
  await page.getByLabel("Mật khẩu").fill(ownerBusinessPassword)
  await page.getByRole("button", { name: "Đăng nhập", exact: true }).click()
  await expect(page).toHaveURL(/\/menu$/)

  await page.goto("/owner/administration")
  const bankConfigurationCard = page.getByText("Activate bank beneficiary configuration", { exact: true })
    .locator("xpath=ancestor::*[@data-slot='card']")
  await bankConfigurationCard.getByLabel("Branch").selectOption({ label: "E2E Delegated Branch" })
  await bankConfigurationCard.getByLabel("Bank name").fill("Disposable E2E Bank")
  await bankConfigurationCard.getByLabel("Account holder").fill("DISPOSABLE E2E BENEFICIARY")
  await bankConfigurationCard.getByLabel("Account identifier").fill("000011112222")
  await bankConfigurationCard.getByRole("button", { name: "Verify & activate configuration" }).click()
  await expect(page.getByRole("alert").filter({ hasText: "Bank beneficiary configuration activated" }))
    .toBeVisible()
  await expect(page.getByText("Disposable E2E Bank · ••••2222", { exact: true })).toBeVisible()

  const workforceUsername = page.getByLabel("Username", { exact: true })
  const workforceInvitationCard = workforceUsername.locator("xpath=ancestor::*[@data-slot='card']")
  await workforceInvitationCard.getByLabel("Branch").selectOption({ label: "E2E Delegated Branch" })
  await workforceUsername.fill("manager-e2e")
  await workforceInvitationCard.getByLabel("Email").fill("manager-e2e@example.test")
  await workforceInvitationCard.getByLabel("Role").selectOption("branch_manager")
  await workforceInvitationCard.getByRole("button", { name: "Invite", exact: true }).click()
  const managerInvitationAlert = await page.getByRole("alert")
    .filter({ hasText: "Delivery token" }).textContent()
  const managerInvitationToken = deliveryToken(managerInvitationAlert ?? "")

  const workforcePassword = "E2E workforce password 2026!"
  await page.goto(`/workforce/invitation?token=${encodeURIComponent(managerInvitationToken)}`)
  await page.getByLabel("Password", { exact: true }).fill(workforcePassword)
  await page.getByLabel("Confirm password").fill(workforcePassword)
  await page.getByRole("button", { name: "Activate account" }).click()
  await expect(page.getByText("Account activated")).toBeVisible()

  await signOutBusinessSession(page)
  await page.goto("/sign-in")
  await page.getByLabel("Organization ID").fill(workforceOrganizationId)
  await page.getByLabel("Tên đăng nhập").fill("manager-e2e")
  await page.getByLabel("Mật khẩu").fill(workforcePassword)
  await page.getByRole("button", { name: "Đăng nhập", exact: true }).click()
  await expect(page).toHaveURL(/\/menu$/)

  await page.goto("/owner/administration")
  const delegationCard = page.locator("#delegation-manager").locator("xpath=ancestor::*[@data-slot='card']")
  await delegationCard.getByLabel("Manager").selectOption({ label: "manager-e2e" })
  await delegationCard.getByLabel("Branch").selectOption({ label: "E2E Delegated Branch" })
  await delegationCard.getByRole("button", { name: "Create delegation" }).click()
  await expect(page.getByRole("alert").filter({ hasText: "Manager delegation created" })).toBeVisible()
  const delegationList = page.getByText("Manager invitation delegations", { exact: true })
    .locator("xpath=ancestor::*[@data-slot='card']")
  const delegationId = (await delegationList.locator("p").filter({ hasText: /^[0-9a-f-]{36}$/ }).first().textContent())?.trim()
  if (!delegationId) throw new Error("Delegation ID was not present in the Owner UI")

  await page.goto("/manager/workforce-invitations")
  await page.getByLabel("Delegation ID").fill(delegationId)
  await page.getByLabel("Staff username").fill("staff-e2e")
  await page.getByLabel("Staff email").fill("staff-e2e@example.test")
  await page.getByRole("button", { name: "Invite Staff" }).click()
  const staffInvitationAlert = await page.getByRole("alert")
    .filter({ hasText: "Delivery token" }).textContent()
  const staffInvitationToken = deliveryToken(staffInvitationAlert ?? "")

  await signOutBusinessSession(page)
  await page.goto(`/workforce/invitation?token=${encodeURIComponent(staffInvitationToken)}`)
  await page.getByLabel("Password", { exact: true }).fill(workforcePassword)
  await page.getByLabel("Confirm password").fill(workforcePassword)
  await page.getByRole("button", { name: "Activate account" }).click()
  await expect(page.getByText("Account activated")).toBeVisible()

  await page.goto("/sign-in")
  await page.getByLabel("Organization ID").fill(workforceOrganizationId)
  await page.getByLabel("Tên đăng nhập").fill("staff-e2e")
  await page.getByLabel("Mật khẩu").fill(workforcePassword)
  await page.getByRole("button", { name: "Đăng nhập", exact: true }).click()
  await expect(page).toHaveURL(/\/menu$/)

  await page.goto("/owner/administration")
  const staffAccount = page.getByText("staff-e2e", { exact: true }).locator("xpath=ancestor::div[contains(@class, 'rounded-lg')][1]")
  await staffAccount.getByRole("button", { name: "Suspend account" }).click()
  const suspensionDialog = page.getByRole("alertdialog")
  await suspensionDialog.getByLabel("Reason").fill("E2E delegated Staff suspension")
  await suspensionDialog.getByRole("button", { name: "Confirm" }).click()
  await expect(page.getByRole("alert").filter({ hasText: "Workforce account suspended" })).toBeVisible()
  await page.goto("/menu")
  await expect(page).toHaveURL(/\/sign-in$/)

  await page.goto("/owner/administration")
  const departingOwnerMembership = page.getByText("Second E2E Owner", { exact: true })
    .locator("xpath=ancestor::div[contains(@class, 'rounded-lg')][1]")
  await departingOwnerMembership.getByRole("button", { name: "Request departure" }).click()
  const departureDialog = page.getByRole("alertdialog")
  await departureDialog.getByLabel("Reason").fill("E2E voluntary departure proof")
  await departureDialog.getByRole("button", { name: "Confirm" }).click()
  await expect(page.getByRole("alert").filter({ hasText: "Departure request recorded" })).toBeVisible()
  const departureAdvance = advanceGovernance("depart")
  expect(departureAdvance.status).toBe("executed")

  await page.evaluate(async () => {
    const token = sessionStorage.getItem("after-four.owner-csrf-token")
    await fetch("/api/v1/owner/session", {
      method: "DELETE", credentials: "include", headers: { "X-Owner-CSRF-Token": token ?? "" },
    })
    sessionStorage.removeItem("after-four.owner-csrf-token")
    window.dispatchEvent(new Event("after-four:owner-session-expired"))
  })
  await setAuthenticatorPresent(cdp, secondOwnerAuthenticator, false)
  await setAuthenticatorPresent(cdp, ownerAuthenticator, true)
  await page.goto("/owner/sign-in")
  await page.getByLabel("Email").fill(fixture.owner_email)
  await page.getByRole("button", { name: "Continue with passkey" }).click()
  await expect(page).toHaveURL(/\/owner\/administration$/)

  await expect(page.getByText("Second E2E Owner", { exact: true })
    .locator("xpath=ancestor::div[contains(@class, 'rounded-lg')][1]"))
    .toContainText("departed")

  await page.getByLabel("New Owner email").fill("removal-owner-e2e@example.test")
  await page.getByLabel("Display name").fill("Removal E2E Owner")
  await page.getByLabel("Governance reason").fill("Exercise equal-Owner removal after departure")
  await page.getByRole("button", { name: "Propose", exact: true }).click()
  await expect(page.getByRole("alert").filter({ hasText: "Owner proposal recorded" })).toBeVisible()
  const removalOwnerAdvance = advanceGovernance("add")
  if (!removalOwnerAdvance.delivery_token) throw new Error("Scheduled removal-test Owner addition did not issue its invitation")
  const removalOwnerInvitationToken = removalOwnerAdvance.delivery_token

  await page.evaluate(async () => {
    const token = sessionStorage.getItem("after-four.owner-csrf-token")
    await fetch("/api/v1/owner/session", {
      method: "DELETE", credentials: "include", headers: { "X-Owner-CSRF-Token": token ?? "" },
    })
    sessionStorage.removeItem("after-four.owner-csrf-token")
    window.dispatchEvent(new Event("after-four:owner-session-expired"))
  })
  await setAuthenticatorPresent(cdp, ownerAuthenticator, false)
  const removalOwnerAuthenticator = await addAuthenticator(cdp, "usb")
  await page.goto(`/owner/invitation?token=${encodeURIComponent(removalOwnerInvitationToken)}`)
  await page.getByLabel("Passkey label").fill("Removal E2E Owner passkey")
  await page.getByRole("button", { name: "Enroll passkey and accept" }).click()
  await expect(page.getByText("Your membership is active")).toBeVisible()

  await page.goto("/owner/sign-in")
  await page.getByLabel("Email").fill("removal-owner-e2e@example.test")
  await page.getByRole("button", { name: "Continue with passkey" }).click()
  await expect(page).toHaveURL(/\/owner\/administration$/)
  await expect(page.getByRole("heading", { name: "Organizations, people, and governance" })).toBeVisible()

  await page.evaluate(async () => {
    const token = sessionStorage.getItem("after-four.owner-csrf-token")
    await fetch("/api/v1/owner/session", {
      method: "DELETE", credentials: "include", headers: { "X-Owner-CSRF-Token": token ?? "" },
    })
    sessionStorage.removeItem("after-four.owner-csrf-token")
    window.dispatchEvent(new Event("after-four:owner-session-expired"))
  })
  await setAuthenticatorPresent(cdp, removalOwnerAuthenticator, false)
  await setAuthenticatorPresent(cdp, ownerAuthenticator, true)
  await page.goto("/owner/sign-in")
  await page.getByLabel("Email").fill(fixture.owner_email)
  await page.getByRole("button", { name: "Continue with passkey" }).click()
  await expect(page).toHaveURL(/\/owner\/administration$/)

  const removalOwnerMembership = page.getByText("Removal E2E Owner", { exact: true })
    .locator("xpath=ancestor::div[contains(@class, 'rounded-lg')][1]")
  await removalOwnerMembership.getByRole("button", { name: "Permanent removal" }).click()
  const removalDialog = page.getByRole("alertdialog")
  await removalDialog.getByLabel("Reason").fill("E2E equal-Owner removal proof")
  await removalDialog.getByRole("button", { name: "Confirm" }).click()
  await expect(page.getByRole("alert").filter({ hasText: "Removal proposal recorded" })).toBeVisible()

  await cdp.send("WebAuthn.removeVirtualAuthenticator", { authenticatorId: ownerAuthenticator })
  await cdp.send("WebAuthn.removeVirtualAuthenticator", { authenticatorId: secondOwnerAuthenticator })
  await cdp.send("WebAuthn.removeVirtualAuthenticator", { authenticatorId: removalOwnerAuthenticator })
  await setAuthenticatorPresent(cdp, rootAuthenticator, true)
  await page.goto("/platform/administration/owners")
  await page.getByRole("button", { name: "Review & countersign" }).click()
  await page.getByLabel("Independent review reason").fill("Independent permanence and continuity review completed")
  await page.getByRole("button", { name: "Verify & countersign" }).click()
  await expect(page.getByRole("alert").filter({ hasText: "Proposal countersigned" })).toBeVisible()
  const removalAdvance = advanceGovernance("remove")
  expect(removalAdvance.status).toBe("executed")

  await page.goto("/platform/administration/support")
  await page.getByRole("button", { name: "Activate" }).click()
  await expect(page.getByRole("alert").filter({ hasText: "Support access activated" })).toBeVisible()

  await page.getByRole("link", { name: "Global audit log" }).click()
  await expect(page.getByRole("heading", { name: "Global audit log" })).toBeVisible()
  await page.getByRole("button", { name: "Refresh" }).click()
  await expect(page.getByText("platform.brand.created", { exact: true })).toBeVisible()
  await expect(page.getByText("owner.support.access_approved", { exact: true })).toBeVisible()

  const backupAuthenticator = await addAuthenticator(cdp, "internal", false)
  let confirmBackupSwitch: (() => void) | undefined
  const backupSwitchCompleted = new Promise<void>((resolve) => { confirmBackupSwitch = resolve })
  const switchToBackup = async (response: { url: () => string; ok: () => boolean }) => {
    if (response.ok() && response.url().endsWith("/api/v1/platform/root/step-up/verification")) {
      await setAuthenticatorPresent(cdp, rootAuthenticator, false)
      await setAuthenticatorPresent(cdp, backupAuthenticator, true)
      confirmBackupSwitch?.()
    }
  }
  page.on("response", switchToBackup)
  await page.getByRole("link", { name: "Security center" }).click()
  await page.getByLabel("Factor label").fill("E2E removable Root factor")
  await page.getByRole("button", { name: "Verify & add factor" }).click()
  await expect(page.getByRole("alert").filter({ hasText: "Root factor added" })).toBeVisible()
  await backupSwitchCompleted
  page.off("response", switchToBackup)

  await setAuthenticatorPresent(cdp, backupAuthenticator, false)
  await setAuthenticatorPresent(cdp, rootAuthenticator, true)
  const removableFactor = page.getByRole("row").filter({ hasText: "E2E removable Root factor" })
  await removableFactor.getByRole("button", { name: "Revoke" }).click()
  await page.getByLabel("Revocation reason").fill("E2E factor lifecycle proof")
  await page.getByRole("button", { name: "Revoke factor" }).click()
  await expect(page).toHaveURL(/\/platform\/sign-in$/)
  await cdp.send("WebAuthn.removeVirtualAuthenticator", { authenticatorId: backupAuthenticator })

  await page.getByRole("button", { name: "Verify and continue" }).click()
  await expect(page).toHaveURL(/\/platform\/administration\/overview$/)

  const recoveryAuthorization = authorizeRootRecovery(recoveryCodes)
  await setAuthenticatorPresent(cdp, rootAuthenticator, false)
  const replacementInternal = await addAuthenticator(cdp, "internal")
  await page.goto("/platform/recovery")
  await page.getByLabel("Short-lived recovery enrollment token").fill(recoveryAuthorization.enrollment_token)
  await page.getByLabel("Replacement factor label").fill("E2E recovered platform factor")
  await page.getByRole("button", { name: "Register replacement 1" }).click()
  await expect(page.getByText(/First replacement registered/)).toBeVisible()

  await cdp.send("WebAuthn.removeVirtualAuthenticator", { authenticatorId: replacementInternal })
  const replacementRootAuthenticator = await addAuthenticator(cdp, "usb")
  await page.getByRole("button", { name: "Register replacement 2" }).click()
  await expect(page.getByText("Recovery complete — rotate offline custody", { exact: true })).toBeVisible()
  await expect(page.locator("code")).toHaveCount(2)

  await cdp.send("WebAuthn.removeVirtualAuthenticator", { authenticatorId: rootAuthenticator })
  await setAuthenticatorPresent(cdp, replacementRootAuthenticator, true)
  await page.goto("/platform/sign-in")
  await page.getByRole("button", { name: "Verify and continue" }).click()
  await expect(page).toHaveURL(/\/platform\/administration\/overview$/)
  expireRootSessions()
  await page.reload()
  await expect(page).toHaveURL(/\/platform\/sign-in$/)

  await page.setViewportSize({ width: 820, height: 1180 })
  const dimensions = await page.evaluate(() => ({
    client: document.documentElement.clientWidth,
    scroll: document.documentElement.scrollWidth,
  }))
  expect(dimensions.scroll).toBeLessThanOrEqual(dimensions.client + 1)
})
