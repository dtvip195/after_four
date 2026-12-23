import { expect, test } from "@playwright/test"
import { messages } from "@after-four/contracts"

import {
  freshRootTotp,
  installManagedDeviceIngress,
  seedBranchReadiness,
  seedPlatformFixture,
  totpCode,
} from "./platform-administration-test-support"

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
  await installManagedDeviceIngress(page, fixture.device_identity)

  await page.goto("/platform/bootstrap")
  await page.getByLabel("Mã khởi tạo do máy chủ cấp").fill(fixture.bootstrap_token)
  await page.getByLabel("Tài khoản Gốc").fill(rootAccount)
  await page.getByLabel("Mã PIN Gốc", { exact: true }).fill(rootPin)
  await page.getByLabel("Xác nhận mã PIN Gốc").fill(rootPin)
  await page.getByRole("button", { name: "Tạo mã PIN và thông tin khôi phục" }).click()
  await expect(page.getByText("Lưu cả hai thông tin xác thực ngoại tuyến ngay")).toBeVisible()

  const displayedSecrets = await page.locator("code").allTextContents()
  expect(displayedSecrets.filter((value) => value.startsWith("AF-PR-"))).toHaveLength(1)
  expect(displayedSecrets.filter((value) => value.startsWith("AF-TR-"))).toHaveLength(1)
  const pinResetKey = displayedSecrets.find((value) => value.startsWith("AF-PR-"))
  const totpRecoveryKey = displayedSecrets.find((value) => value.startsWith("AF-TR-"))
  const enrollmentSecret = displayedSecrets.find((value) => !value.startsWith("AF-") && value.length >= 16)
  if (!pinResetKey || !totpRecoveryKey || !enrollmentSecret) {
    throw new Error("Root bootstrap credentials were not displayed")
  }
  await page.getByLabel(/Tôi đã lưu Khóa Đặt lại PIN/).check()
  await page.getByLabel("Xác nhận bằng mã sáu chữ số hiện tại").fill(totpCode(enrollmentSecret))
  await page.getByRole("button", { name: "Xác nhận ứng dụng xác thực và kích hoạt Gốc" }).click()
  await expect(page.getByText(messages.platform_root.success.activated, { exact: true })).toBeVisible()

  await page.goto("/platform/sign-in")
  await page.getByLabel("Tài khoản quản trị").fill(rootAccount)
  await page.getByLabel("PIN quản trị").fill(rootPin)
  await page.getByLabel("Mã Google Authenticator").fill(freshRootTotp())
  await page.getByRole("button", { name: "Đăng nhập quản trị nền tảng" }).click()
  await expect(page).toHaveURL(/\/platform\/administration\/overview$/)

  await page.getByRole("link", { name: "Chủ sở hữu" }).click()
  const createOwner = page.getByRole("button", { name: "Tạo Chủ sở hữu với xác minh TOTP" })
  await expect(createOwner).toBeEnabled()
  await createOwner.click()
  await expect(page.getByRole("alert")).toContainText(messages.owner.errors.id_required)
  await expect(page.locator("#field-owner-name-error")).toHaveText(messages.owner.errors.name_required)
  await expect(page.locator("#field-owner-email-error")).toHaveText(messages.owner.errors.owner_email_required)

  await page.getByLabel("Mã Chủ sở hữu").fill("??")
  await page.getByLabel("Email Chủ sở hữu").fill("not-an-email")
  await page.getByLabel("Mật khẩu ban đầu").fill("short")
  await page.getByLabel("Xác nhận mật khẩu").fill("different")
  await createOwner.click()
  await expect(page.locator("#field-owner-id-error")).toHaveText(messages.owner.errors.id_invalid)
  await expect(page.locator("#field-owner-email-error")).toHaveText(messages.owner.errors.owner_email_invalid)
  await expect(page.locator("#field-initial-password-error")).toHaveText(messages.owner.errors.password_invalid)
  await expect(page.locator("#field-confirm-password-error")).toHaveText(messages.owner.errors.password_confirmation_mismatch)

  await page.getByLabel("Mã Chủ sở hữu").fill(ownerId)
  await page.getByLabel("Tên Chủ sở hữu").fill("E2E Equal Owner")
  await page.getByLabel("Email Chủ sở hữu").fill(ownerEmail)
  await page.getByLabel("Mật khẩu ban đầu").fill(ownerPassword)
  await page.getByLabel("Xác nhận mật khẩu").fill(ownerPassword)
  page.once("dialog", (dialog) => void dialog.accept("000000"))
  await createOwner.click()
  await expect(page.getByRole("alert")).toContainText(messages.platform_root.errors.totp_invalid)
  await expect(page.getByLabel("Mã Chủ sở hữu")).toHaveValue(ownerId)
  await expect(createOwner).toBeEnabled()

  let ownerCreateRequests = 0
  let releaseOwnerCreation: (() => void) | undefined
  await page.route("**/api/v1/platform/administration/owners", async (route) => {
    if (route.request().method() === "POST") {
      ownerCreateRequests += 1
      await new Promise<void>((resolve) => { releaseOwnerCreation = resolve })
    }
    await route.fallback()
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

  await page.getByLabel("Mã Chủ sở hữu").fill(ownerId)
  await page.getByLabel("Tên Chủ sở hữu").fill("Duplicate E2E Owner")
  await page.getByLabel("Email Chủ sở hữu").fill("owner.duplicate@example.test")
  await page.getByLabel("Mật khẩu ban đầu").fill(ownerPassword)
  await page.getByLabel("Xác nhận mật khẩu").fill(ownerPassword)
  await acceptRootStepUp(page)
  await createOwner.click()
  await expect(page.locator("#field-owner-id-error")).toHaveText(messages.owner.errors.id_taken)
  await expect(page.getByText(ownerId, { exact: true })).toHaveCount(1)
  await expect(createOwner).toBeEnabled()

  await page.getByRole("link", { name: "Thương hiệu" }).click()
  await page.getByLabel("Tên thương hiệu").fill("E2E Platform Brand")
  await page.getByLabel("Mã thương hiệu / đường dẫn").fill(brandSlug)
  await acceptRootStepUp(page)
  await page.getByRole("button", { name: "Tạo Thương hiệu với xác minh TOTP" }).click()
  await expect(page.getByRole("alert").filter({ hasText: messages.brand.success.created })).toBeVisible()
  const brandDetail = page.getByText("Chi tiết Thương hiệu → lời mời phân công Chủ sở hữu", { exact: true })
    .locator("xpath=ancestor::*[@data-slot='card']")
  await expect(brandDetail.getByText("E2E Platform Brand", { exact: true })).toBeVisible()

  await page.getByLabel("Chủ sở hữu hiện có chưa được phân công").selectOption({ label: `E2E Equal Owner · ${ownerId}` })
  await acceptRootStepUp(page)
  await page.getByRole("button", { name: "Mời Chủ sở hữu vào Thương hiệu" }).click()
  await expect(page.getByRole("alert").filter({ hasText: messages.owner.success.admission_invitation_issued })).toBeVisible()
  const invitationToken = await page.getByTestId("owner-assignment-invitation-token").textContent()
  if (!invitationToken) throw new Error("Owner assignment invitation token was not shown")

  await page.goto(`/owner/invitation#token=${encodeURIComponent(invitationToken)}`)
  await page.getByLabel("Mã chủ sở hữu").fill(ownerId)
  await page.getByLabel("Mật khẩu", { exact: true }).fill(ownerPassword)
  await page.getByLabel("Xác nhận mật khẩu").fill(ownerPassword)
  await page.getByRole("button", { name: "Chấp nhận bổ nhiệm" }).click()
  await expect(page.getByText(messages.owner.success.appointment_activated, { exact: true })).toBeVisible()

  await page.goto("/platform/administration/owners")
  await page.getByLabel("Mã Chủ sở hữu").fill(secondOwnerId)
  await page.getByLabel("Tên Chủ sở hữu").fill("E2E Second Equal Owner")
  await page.getByLabel("Email Chủ sở hữu").fill(secondOwnerEmail)
  await page.getByLabel("Mật khẩu ban đầu").fill(ownerPassword)
  await page.getByLabel("Xác nhận mật khẩu").fill(ownerPassword)
  await acceptRootStepUp(page)
  await page.getByRole("button", { name: "Tạo Chủ sở hữu với xác minh TOTP" }).click()
  await expect(page.getByRole("alert").filter({ hasText: messages.owner.success.created })).toBeVisible()

  await page.getByRole("link", { name: "Thương hiệu" }).click()
  await page.getByLabel("Chủ sở hữu hiện có chưa được phân công").selectOption({
    label: `E2E Second Equal Owner · ${secondOwnerId}`,
  })
  await acceptRootStepUp(page)
  await page.getByRole("button", { name: "Mời Chủ sở hữu vào Thương hiệu" }).click()
  await expect(page.getByRole("alert").filter({
    hasText: messages.owner.success.admission_invitation_issued,
  })).toBeVisible()
  const secondInvitationToken = await page.getByTestId("owner-assignment-invitation-token").textContent()
  if (!secondInvitationToken) throw new Error("Second Owner assignment invitation token was not shown")

  await page.goto(`/owner/invitation#token=${encodeURIComponent(secondInvitationToken)}`)
  await page.getByLabel("Mã chủ sở hữu").fill(secondOwnerId)
  await page.getByLabel("Mật khẩu", { exact: true }).fill(ownerPassword)
  await page.getByLabel("Xác nhận mật khẩu").fill(ownerPassword)
  await page.getByRole("button", { name: "Chấp nhận bổ nhiệm" }).click()
  await expect(page.getByText(messages.owner.success.appointment_activated, { exact: true })).toBeVisible()

  await page.goto("/owner/sign-in")
  await page.getByLabel("Mã thương hiệu").fill(brandSlug)
  await page.getByLabel("Mã chủ sở hữu").fill(ownerId)
  await page.getByLabel("Mật khẩu").fill(ownerPassword)
  const ownerSignInResponse = page.waitForResponse((response) =>
    response.url().endsWith("/api/v1/owner/authentication/verification")
  )
  await page.getByRole("button", { name: "Đăng nhập" }).click()
  const signInResponse = await ownerSignInResponse
  expect(signInResponse.status(), await signInResponse.text()).toBe(201)
  await expect(page).toHaveURL(/\/owner\/dashboard$/)
  await expect(page.locator("header").getByText("Nền tảng chủ sở hữu", { exact: true })).toBeVisible()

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

  await page.locator('nav[aria-label="Điều hướng chủ sở hữu"]').getByRole("link", { name: "Thương hiệu" }).click()
  await expect(page).toHaveURL(/\/owner\/branches$/)

  await page.getByLabel("Tên chi nhánh").fill("E2E Branch")
  await page.getByLabel("Múi giờ").fill("Asia/Tokyo")
  await page.getByRole("button", { name: "Tạo chi nhánh" }).click()
  await expect(page.getByRole("status").filter({ hasText: messages.branch.success.created_suspended })).toBeVisible()

  await page.goto("/owner/employees")
  await page.getByRole("button", { name: "Nhân viên", exact: true }).click()
  await page.locator("#employee-code").fill("manager.e2e")
  await page.locator("#employee-name").fill("E2E Manager")
  await page.locator("#employee-type").selectOption("manager")
  await page.locator("#employee-password").fill(workforcePassword)
  await page.locator("#employee-password-confirmation").fill(workforcePassword)
  await page.getByRole("button", { name: "Lưu", exact: true }).click()
  await expect(page.getByRole("status").filter({ hasText: messages.workforce.success.employee_created })).toBeVisible()

  await page.goto("/owner/settings/permissions")
  await page.getByRole("button", { name: "Mở thêm khu vực chủ sở hữu" }).click()
  await page.getByRole("menuitem", { name: "Quyền truy cập" }).click()
  await page.getByLabel("Tên hồ sơ").fill("E2E Branch Manager")
  await page.getByLabel("Mô tả").fill("Quyền tiếp nhận quản lý tại chi nhánh được phân công")
  await page.getByLabel(/Xem thực đơn/).check()
  await page.getByText("Xem đơn hàng", { exact: true }).click()
  await page.getByRole("button", { name: "Tạo bản nháp" }).click()
  await expect(page.getByRole("alert").filter({ hasText: messages.permissions.success.draft_created })).toBeVisible()
  await page.getByRole("button", { name: "Xuất bản" }).click()
  await expect(page.getByRole("alert").filter({ hasText: messages.permissions.success.revision_published })).toBeVisible()

  await page.goto("/owner/employees")
  const managerRow = page.locator("tr").filter({ hasText: "manager.e2e" }).first()
  await managerRow.click()
  await page.locator("#employee-detail").getByRole("button", { name: "Cập nhật", exact: true }).click()
  await page.getByRole("button", { name: "Thêm chi nhánh" }).click()
  await page.getByLabel("Chi nhánh", { exact: true }).selectOption({ label: "E2E Branch" })
  await page.getByLabel("Hồ sơ quyền đã xuất bản").selectOption({ label: "E2E Branch Manager · phiên bản 1" })
  await page.getByRole("button", { name: "Lưu", exact: true }).click()
  await expect(page.getByRole("status").filter({ hasText: messages.workforce.success.employee_updated })).toBeVisible()

  seedBranchReadiness(brandSlug, "E2E Branch")
  await page.goto("/owner/growth")
  await expect(page.getByText("Đã phân công quản lý", { exact: true })).toBeVisible()
  page.once("dialog", (dialog) => void dialog.accept(ownerPassword))
  await page.getByRole("button", { name: "Xác minh và lưu" }).click()
  await expect(page.getByRole("alert").filter({ hasText: messages.brand.success.branch_settings_verified })).toBeVisible()
  page.once("dialog", (dialog) => void dialog.accept(ownerPassword))
  await page.getByRole("button", { name: "Kích hoạt" }).click()
  await expect(page.getByRole("alert").filter({ hasText: messages.brand.success.branch_activated })).toBeVisible()

  await page.goto("/sign-in")
  await page.getByLabel("Mã thương hiệu").fill(brandSlug)
  await page.getByLabel("Tên đăng nhập").fill("manager.e2e")
  await page.getByLabel("Mật khẩu").fill(workforcePassword)
  const branchMembershipsResponse = page.waitForResponse((response) =>
    response.url().endsWith("/api/v1/auth/session/branches") && response.request().method() === "GET"
  )
  const branchSelectionResponse = page.waitForResponse((response) =>
    response.url().endsWith("/api/v1/auth/session/branch") && response.request().method() === "PATCH"
  )
  await page.getByRole("button", { name: "Đăng nhập" }).click()
  const branchMemberships = await branchMembershipsResponse
  expect(branchMemberships.status(), await branchMemberships.text()).toBe(200)
  const branchMembershipsPayload = await branchMemberships.json() as { memberships?: unknown[] }
  expect(branchMembershipsPayload.memberships).toHaveLength(1)
  const branchSelection = await branchSelectionResponse
  expect(branchSelection.status(), await branchSelection.text()).toBe(200)
  await expect(page).toHaveURL(/\/dashboard$/)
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
  await page.getByLabel("Tài khoản Gốc").fill(rootAccount)
  await page.getByLabel("Khóa Khôi phục TOTP").fill(pinResetKey)
  await page.getByRole("button", { name: "Tiếp tục đăng ký ứng dụng xác thực" }).click()
  await expect(page.getByRole("alert").filter({
    hasText: messages.platform_root.errors.root_recovery_failed_title,
  })).toBeVisible()

  await page.getByLabel("Khóa Khôi phục TOTP").fill(totpRecoveryKey)
  await page.getByRole("button", { name: "Tiếp tục đăng ký ứng dụng xác thực" }).click()
  await expect(page.getByText("Đăng ký ứng dụng xác thực thay thế", { exact: true })).toBeVisible()
  const replacementSecret = await page.locator("code").textContent()
  if (!replacementSecret) throw new Error("Replacement TOTP secret was not shown")

  const recoveryConfirmationRequest = page.waitForRequest((request) =>
    request.url().endsWith("/api/v1/platform/root/recovery/totp/confirmation")
      && request.method() === "POST"
  )
  await page.getByLabel("Xác nhận ứng dụng thay thế bằng mã hiện tại").fill(totpCode(replacementSecret))
  await page.getByRole("button", { name: "Thay ứng dụng xác thực và thu hồi các phiên Gốc" }).click()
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
  await page.getByLabel("Tài khoản Gốc").fill(rootAccount)
  await page.getByLabel("Khóa Khôi phục TOTP").fill(totpRecoveryKey)
  await page.getByRole("button", { name: "Tiếp tục đăng ký ứng dụng xác thực" }).click()
  await expect(page.getByText("Đăng ký ứng dụng xác thực thay thế", { exact: true })).toBeVisible()

  const nextTotpStepDelay = 30_000 - (Date.now() % 30_000) + 1_000
  await page.waitForTimeout(nextTotpStepDelay)
  await page.goto("/platform/sign-in")
  await page.getByLabel("Tài khoản quản trị").fill(rootAccount)
  await page.getByLabel("PIN quản trị").fill(rootPin)
  await page.getByLabel("Mã Google Authenticator").fill(totpCode(enrollmentSecret))
  await page.getByRole("button", { name: "Đăng nhập quản trị nền tảng" }).click()
  await expect(page.getByRole("alert")).toBeVisible()

  await page.getByLabel("Mã Google Authenticator").fill(totpCode(replacementSecret))
  await page.getByRole("button", { name: "Đăng nhập quản trị nền tảng" }).click()
  await expect(page).toHaveURL(/\/platform\/administration\/overview$/)

  await page.goto("/platform/administration/audit")
  await expect(page.getByText("platform.root.totp_recovery.completed", { exact: false })).toBeVisible()
})
