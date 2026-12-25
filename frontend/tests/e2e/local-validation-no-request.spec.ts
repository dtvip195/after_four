import { expect, test } from "@playwright/test"
import { messages } from "@after-four/contracts"

test("authentication and Root ceremonies reject malformed local input without mutation requests", async ({ page }) => {
  let mutationRequests = 0
  await page.route("**/api/v1/**", async (route) => {
    if (route.request().method() !== "GET") mutationRequests += 1
    if (new URL(route.request().url()).pathname === "/api/v1/auth/session-availability") {
      await route.fulfill({ status: 204 })
      return
    }
    await route.fulfill({ status: 401, json: { error: { code: "authentication_required" } } })
  })

  await page.goto("/platform/sign-in")
  await page.getByLabel("Tài khoản quản trị").fill(" xx")
  await page.getByLabel("PIN quản trị").fill("12345678")
  await page.getByLabel("Mã Google Authenticator").fill("123456")
  const rootSignIn = page.getByRole("button", { name: "Đăng nhập quản trị nền tảng" })
  await expect(rootSignIn).toBeEnabled()
  await rootSignIn.click()
  await expect(page.getByRole("alert").filter({ hasText: messages.common.errors.invalid_input })).toBeVisible()

  await page.goto("/platform/bootstrap")
  await page.getByLabel("Mã khởi tạo do máy chủ cấp").fill("token")
  await page.getByLabel("Tài khoản Gốc").fill(" xx")
  await page.getByLabel("Mã PIN Gốc", { exact: true }).fill("12345678")
  await page.getByLabel("Xác nhận mã PIN Gốc").fill("12345678")
  const bootstrap = page.getByRole("button", { name: "Tạo mã PIN và thông tin khôi phục" })
  await expect(bootstrap).toBeEnabled()
  await bootstrap.click()
  await expect(page.getByRole("alert").filter({ hasText: messages.common.errors.invalid_input })).toBeVisible()

  await page.goto("/platform/recovery?mode=pin")
  await page.getByLabel("Tài khoản Gốc").fill("xx")
  await page.getByLabel("Khóa Đặt lại PIN").fill("12345678901234567890")
  const recovery = page.getByRole("button", { name: "Tiếp tục đặt lại mã PIN" })
  await expect(recovery).toBeEnabled()
  await recovery.click()
  await expect(page.getByRole("alert").filter({ hasText: messages.common.errors.invalid_input })).toBeVisible()

  await page.goto("/owner/sign-in")
  await page.getByLabel("Mã thương hiệu").fill(" ")
  await page.getByLabel("Mã chủ sở hữu").fill(" ")
  await page.getByLabel("Mật khẩu").fill("x")
  const ownerSignIn = page.getByRole("button", { name: "Đăng nhập", exact: true })
  await expect(ownerSignIn).toBeEnabled()
  await ownerSignIn.click()
  await expect(page.locator("#owner-brand-id-error")).toHaveText(messages.authentication.errors.sign_in_brand_required)
  await expect(page.locator("#owner-id-error")).toHaveText(messages.authentication.errors.sign_in_account_required)

  await page.goto("/sign-in")
  const signIn = page.getByRole("button", { name: "Đăng nhập", exact: true })
  await signIn.click()
  await expect(page.getByRole("alert").filter({ hasText: messages.authentication.errors.sign_in_brand_required })).toBeVisible()
  await expect(page.getByRole("alert").filter({ hasText: messages.authentication.errors.sign_in_account_required })).toBeVisible()
  await expect(page.getByRole("alert").filter({ hasText: messages.authentication.errors.sign_in_password_required })).toBeVisible()

  await page.getByLabel("Mã thương hiệu").fill("mã không hợp lệ")
  await page.getByLabel("Tên đăng nhập").fill("manager")
  await page.getByLabel("Mật khẩu").fill("password")
  await signIn.click()
  await expect(page.getByRole("alert").first()).toContainText(messages.authentication.errors.sign_in_brand_format)

  expect(mutationRequests).toBe(0)
})

test("invitation and recovery forms explain invalid input without mutation requests", async ({ page }) => {
  let mutationRequests = 0
  await page.route("**/api/v1/**", async (route) => {
    if (route.request().method() !== "GET") mutationRequests += 1
    if (new URL(route.request().url()).pathname === "/api/v1/auth/session-availability") {
      await route.fulfill({ status: 204 })
      return
    }
    await route.fulfill({ status: 422, json: { error: { code: "invalid_request", message: messages.common.errors.invalid_request } } })
  })

  await page.goto("/workforce/invitation")
  const workforceInvitation = page.getByRole("button", { name: "Kích hoạt tài khoản" })
  await expect(workforceInvitation).toBeEnabled()
  await workforceInvitation.click()
  await expect(page.getByRole("alert").first()).toContainText(messages.workforce.errors.workforce_invitation_token_required)
  await expect(page.getByRole("alert").first()).toContainText(messages.workforce.errors.password_required)

  await page.goto("/workforce/recovery")
  await page.getByLabel("Mật khẩu mới", { exact: true }).fill("too-short")
  await page.getByLabel("Xác nhận mật khẩu mới").fill("different")
  const workforceRecovery = page.getByRole("button", { name: "Thay mật khẩu" })
  await expect(workforceRecovery).toBeEnabled()
  await workforceRecovery.click()
  await expect(page.getByRole("alert").first()).toContainText(messages.workforce.errors.workforce_recovery_token_required)
  await expect(page.getByRole("alert").first()).toContainText(messages.workforce.errors.password_invalid)
  await expect(page.getByRole("alert").first()).toContainText(messages.workforce.errors.password_confirmation_mismatch)

  expect(mutationRequests).toBe(0)
})
