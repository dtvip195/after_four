import { expect, test } from "@playwright/test"
import { messages } from "@after-four/contracts"

test("PIN and TOTP bootstrap displays independent recovery credentials once", async ({ page }) => {
  const pinResetKey = "AF-PR-ONE-TIME-PIN-RESET"
  const totpRecoveryKey = "AF-TR-ONE-TIME-TOTP-RECOVERY"
  let initializeRequests = 0
  let confirmationRequests = 0

  await page.route("**/api/v1/**", async (route) => {
    const path = new URL(route.request().url()).pathname
    if (path === "/api/v1/platform/root/session" || path === "/api/v1/owner/session" || path === "/api/v1/auth/session") {
      await route.fulfill({ status: 401, json: { error: { code: "authentication_required" } } })
      return
    }
    if (path === "/api/v1/platform/root/bootstrap/initialize") {
      initializeRequests += 1
      expect(route.request().postDataJSON()).toEqual({
        token: "bootstrap-token", account_identifier: "after-four-root",
        pin: "86420975", pin_confirmation: "86420975",
      })
      await route.fulfill({ status: 201, json: {
        manual_entry_key: "JBSWY3DPEHPK3PXP",
        provisioning_uri: "otpauth://totp/AFTER%20FOUR:after-four-root?secret=JBSWY3DPEHPK3PXP",
        qr_code_data_url: "data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg'/%3E",
        recovery_credentials: { pin_reset_key: pinResetKey, totp_recovery_key: totpRecoveryKey },
      } })
      return
    }
    if (path === "/api/v1/platform/root/bootstrap/confirmation") {
      confirmationRequests += 1
      expect(route.request().postDataJSON()).toEqual({
        token: "bootstrap-token", totp_code: "123456", recovery_materials_acknowledged: true,
      })
      await route.fulfill({ status: 201, json: { activated: true } })
      return
    }
    await route.fulfill({ status: 404, json: { error: { code: "not_found" } } })
  })

  await page.goto("/platform/bootstrap")
  await page.getByLabel("Server-issued bootstrap token").fill("bootstrap-token")
  await page.getByLabel("Root Account").fill("after-four-root")
  await page.getByLabel("Root PIN", { exact: true }).fill("86420975")
  await page.getByLabel("Confirm Root PIN").fill("86420975")
  await page.getByRole("button", { name: "Create PIN and recovery credentials" }).click()

  await expect(page.getByText(pinResetKey, { exact: true })).toBeVisible()
  await expect(page.getByText(totpRecoveryKey, { exact: true })).toBeVisible()
  await page.getByLabel(/I saved the PIN Reset Key/).check()
  await page.getByLabel("Confirm with the current six-digit code").fill("123456")
  await page.getByRole("button", { name: "Confirm authenticator and activate Root" }).click()

  await expect(page.getByText(messages.platform_root.success.activated, { exact: true })).toBeVisible()
  await expect(page.getByText(pinResetKey, { exact: true })).toHaveCount(0)
  await expect(page.getByText(totpRecoveryKey, { exact: true })).toHaveCount(0)
  expect(initializeRequests).toBe(1)
  expect(confirmationRequests).toBe(1)
})

test("an operator can explicitly restart an incomplete bootstrap after losing the one-time response", async ({ page }) => {
  let restartRequests = 0

  await page.route("**/api/v1/**", async (route) => {
    const path = new URL(route.request().url()).pathname
    if (path === "/api/v1/platform/root/session" || path === "/api/v1/owner/session" || path === "/api/v1/auth/session") {
      await route.fulfill({ status: 401, json: { error: { code: "authentication_required" } } })
      return
    }
    if (path === "/api/v1/platform/root/bootstrap/restart") {
      restartRequests += 1
      expect(route.request().postDataJSON()).toEqual({ token: "bootstrap-token" })
      await route.fulfill({ status: 204 })
      return
    }
    await route.fulfill({ status: 404, json: { error: { code: "not_found" } } })
  })

  await page.goto("/platform/bootstrap")
  await page.getByLabel("Server-issued bootstrap token").fill("bootstrap-token")
  await page.getByLabel("Root Account").fill("after-four-root")
  await page.getByLabel("Root PIN", { exact: true }).fill("86420975")
  await page.getByLabel("Confirm Root PIN").fill("86420975")
  page.once("dialog", (dialog) => dialog.accept())
  await page.getByRole("button", { name: "Restart incomplete enrollment" }).click()

  await expect(page.getByText("Incomplete enrollment reset", { exact: true })).toBeVisible()
  await expect(page.getByLabel("Root Account")).toHaveValue("")
  await expect(page.getByLabel("Root PIN", { exact: true })).toHaveValue("")
  await expect(page.getByLabel("Confirm Root PIN")).toHaveValue("")
  expect(restartRequests).toBe(1)
})
