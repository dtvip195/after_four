import { expect, test } from "@playwright/test"

test("Platform Owner creation stays actionable and explains an empty form in Vietnamese", async ({ page }) => {
  let stepUpRequests = 0
  let ownerCreateRequests = 0
  await page.addInitScript(() => {
    sessionStorage.setItem("after-four.platform-root-csrf-token", "csrf")
  })
  await page.route("**/api/v1/**", async (route) => {
    const request = route.request()
    const path = new URL(request.url()).pathname
    if (path === "/api/v1/platform/root/session") {
      await route.fulfill({ json: { session: { root_identity_id: "00000000-0000-4000-8000-000000000001" } } })
      return
    }
    if (path === "/api/v1/platform/administration/owners" && request.method() === "GET") {
      await route.fulfill({ json: { data: { owners: [] } } })
      return
    }
    if (path.startsWith("/api/v1/platform/root/step-up/")) {
      stepUpRequests += 1
      await route.fulfill({ status: 204 })
      return
    }
    if (path === "/api/v1/platform/administration/owners" && request.method() === "POST") {
      ownerCreateRequests += 1
      await route.fulfill({ status: 201, json: { data: { owner: { id: "owner-1" } } } })
      return
    }
    await route.fulfill({ status: 404, json: { error: { code: "not_found" } } })
  })

  await page.goto("/platform/administration/owners")
  const createOwner = page.getByRole("button", { name: "Tạo Chủ sở hữu với xác minh TOTP" })
  await expect(createOwner).toBeEnabled()
  await createOwner.click()

  const summary = page.getByRole("alert").filter({ hasText: "Không thể tạo tài khoản chủ sở hữu" })
  await expect(summary).toBeVisible()
  await expect(summary).toBeFocused()
  await expect(summary).toContainText("Vui lòng nhập mã chủ sở hữu.")
  await expect(summary).toContainText("Vui lòng nhập tên chủ sở hữu.")
  await expect(summary).toContainText("Vui lòng nhập email chủ sở hữu.")
  await expect(summary).toContainText("Vui lòng nhập mật khẩu.")
  await expect(summary).toContainText("Vui lòng nhập lại mật khẩu.")
  await expect(page.locator("#field-owner-id-error")).toHaveText("Vui lòng nhập mã chủ sở hữu.")
  await expect(page.locator("#field-owner-name-error")).toHaveText("Vui lòng nhập tên chủ sở hữu.")
  await expect(page.locator("#field-owner-email-error")).toHaveText("Vui lòng nhập email chủ sở hữu.")
  expect(stepUpRequests).toBe(0)
  expect(ownerCreateRequests).toBe(0)
})

test("Platform Owner creation validates fields, preserves corrections, and blocks duplicate submission", async ({ page }) => {
  let stepUpRequests = 0
  let ownerCreateRequests = 0
  let ownerCreated = false
  let releaseOwnerRequest: (() => void) | undefined
  await page.addInitScript(() => {
    sessionStorage.setItem("after-four.platform-root-csrf-token", "csrf")
  })
  await page.route("**/api/v1/**", async (route) => {
    const request = route.request()
    const path = new URL(request.url()).pathname
    if (path === "/api/v1/platform/root/session") {
      await route.fulfill({ json: { session: { root_identity_id: "00000000-0000-4000-8000-000000000001" } } })
      return
    }
    if (path === "/api/v1/platform/administration/owners" && request.method() === "GET") {
      await route.fulfill({ json: { data: { owners: ownerCreated ? [{ id: "owner-1", owner_id: "owner.one", display_name: "Owner One" }] : [] } } })
      return
    }
    if (path.startsWith("/api/v1/platform/root/step-up/")) {
      stepUpRequests += 1
      await route.fulfill({ status: 204 })
      return
    }
    if (path === "/api/v1/platform/administration/owners" && request.method() === "POST") {
      ownerCreateRequests += 1
      await new Promise<void>((resolve) => { releaseOwnerRequest = resolve })
      ownerCreated = true
      await route.fulfill({ status: 201, json: { data: { owner: { id: "owner-1" } } } })
      return
    }
    await route.fulfill({ status: 404, json: { error: { code: "not_found" } } })
  })

  await page.goto("/platform/administration/owners")
  await page.getByLabel("Mã Chủ sở hữu").fill("??")
  await page.getByLabel("Tên Chủ sở hữu").fill("Owner One")
  await page.getByLabel("Email Chủ sở hữu").fill("owner.one@example.test")
  await page.getByLabel("Mật khẩu ban đầu").fill("short")
  await page.getByLabel("Xác nhận mật khẩu").fill("different")
  const createOwner = page.getByRole("button", { name: "Tạo Chủ sở hữu với xác minh TOTP" })
  await createOwner.click()

  await expect(page.locator("#field-owner-id-error")).toHaveText("Mã chủ sở hữu không hợp lệ.")
  await expect(page.locator("#field-initial-password-error")).toHaveText("Mật khẩu phải có từ 12 đến 128 ký tự.")
  await expect(page.locator("#field-confirm-password-error")).toHaveText("Hai lần nhập mật khẩu không khớp.")
  await expect(page.getByLabel("Mã Chủ sở hữu")).toHaveValue("??")
  await expect(page.getByLabel("Tên Chủ sở hữu")).toHaveValue("Owner One")
  expect(stepUpRequests).toBe(0)
  expect(ownerCreateRequests).toBe(0)

  await page.getByLabel("Mã Chủ sở hữu").fill("owner.one")
  await page.getByLabel("Mật khẩu ban đầu").fill("Owner password 2026!")
  await page.getByLabel("Xác nhận mật khẩu").fill("Owner password 2026!")
  await expect(page.getByRole("alert")).toHaveCount(0)
  page.once("dialog", (dialog) => void dialog.accept("123456"))
  await createOwner.click()
  await expect(createOwner).toBeDisabled()
  await createOwner.evaluate((element) => {
    element.click()
    element.click()
  })
  await expect.poll(() => ownerCreateRequests).toBe(1)
  releaseOwnerRequest?.()

  await expect(createOwner).toBeEnabled()
  await expect(page.getByRole("alert")).toContainText("Tạo tài khoản chủ sở hữu thành công.")
  expect(stepUpRequests).toBe(2)
  expect(ownerCreateRequests).toBe(1)
})

test("Platform Owner creation reports invalid TOTP without losing entered values", async ({ page }) => {
  let ownerCreateRequests = 0
  await page.addInitScript(() => {
    sessionStorage.setItem("after-four.platform-root-csrf-token", "csrf")
  })
  await page.route("**/api/v1/**", async (route) => {
    const request = route.request()
    const path = new URL(request.url()).pathname
    if (path === "/api/v1/platform/root/session") {
      await route.fulfill({ json: { session: { root_identity_id: "00000000-0000-4000-8000-000000000001" } } })
      return
    }
    if (path === "/api/v1/platform/administration/owners" && request.method() === "GET") {
      await route.fulfill({ json: { data: { owners: [] } } })
      return
    }
    if (path === "/api/v1/platform/root/step-up/options") {
      await route.fulfill({ status: 204 })
      return
    }
    if (path === "/api/v1/platform/root/step-up/verification") {
      await route.fulfill({ status: 422, json: { error: { code: "totp_invalid", message: "Invalid TOTP." } } })
      return
    }
    if (path === "/api/v1/platform/administration/owners" && request.method() === "POST") {
      ownerCreateRequests += 1
      await route.fulfill({ status: 201, json: { data: { owner: { id: "owner-1" } } } })
      return
    }
    await route.fulfill({ status: 404, json: { error: { code: "not_found" } } })
  })

  await page.goto("/platform/administration/owners")
  await page.getByLabel("Mã Chủ sở hữu").fill("owner.one")
  await page.getByLabel("Tên Chủ sở hữu").fill("Owner One")
  await page.getByLabel("Email Chủ sở hữu").fill("owner.one@example.test")
  await page.getByLabel("Mật khẩu ban đầu").fill("Owner password 2026!")
  await page.getByLabel("Xác nhận mật khẩu").fill("Owner password 2026!")
  page.once("dialog", (dialog) => void dialog.accept("000000"))
  const createOwner = page.getByRole("button", { name: "Tạo Chủ sở hữu với xác minh TOTP" })
  await createOwner.click()

  await expect(page.getByRole("alert")).toContainText("Mã xác thực không chính xác. Vui lòng thử lại.")
  await expect(page.getByLabel("Mã Chủ sở hữu")).toHaveValue("owner.one")
  await expect(page.getByLabel("Tên Chủ sở hữu")).toHaveValue("Owner One")
  await expect(createOwner).toBeEnabled()
  expect(ownerCreateRequests).toBe(0)
})

test("Platform Owner creation associates a duplicate Owner ID error with its field", async ({ page }) => {
  await page.addInitScript(() => {
    sessionStorage.setItem("after-four.platform-root-csrf-token", "csrf")
  })
  page.on("dialog", (dialog) => void dialog.accept("123456"))
  await page.route("**/api/v1/**", async (route) => {
    const request = route.request()
    const path = new URL(request.url()).pathname
    if (path === "/api/v1/platform/root/session") {
      await route.fulfill({ json: { session: { root_identity_id: "00000000-0000-4000-8000-000000000001" } } })
      return
    }
    if (path === "/api/v1/platform/administration/owners" && request.method() === "GET") {
      await route.fulfill({ json: { data: { owners: [] } } })
      return
    }
    if (path.startsWith("/api/v1/platform/root/step-up/")) {
      await route.fulfill({ status: 204 })
      return
    }
    if (path === "/api/v1/platform/administration/owners" && request.method() === "POST") {
      await route.fulfill({ status: 409, json: { error: { code: "id_taken", message: "Owner ID has already been taken." } } })
      return
    }
    await route.fulfill({ status: 404, json: { error: { code: "not_found" } } })
  })

  await page.goto("/platform/administration/owners")
  await page.getByLabel("Mã Chủ sở hữu").fill("owner.one")
  await page.getByLabel("Tên Chủ sở hữu").fill("Owner One")
  await page.getByLabel("Email Chủ sở hữu").fill("owner.one@example.test")
  await page.getByLabel("Mật khẩu ban đầu").fill("Owner password 2026!")
  await page.getByLabel("Xác nhận mật khẩu").fill("Owner password 2026!")
  const createOwner = page.getByRole("button", { name: "Tạo Chủ sở hữu với xác minh TOTP" })
  await createOwner.click()

  await expect(page.locator("#field-owner-id-error")).toHaveText("Mã chủ sở hữu đã tồn tại. Vui lòng sử dụng mã khác.")
  await expect(page.getByRole("alert")).not.toContainText("Owner ID has already been taken.")
  await expect(page.getByLabel("Mã Chủ sở hữu")).toHaveValue("owner.one")
  await expect(createOwner).toBeEnabled()
})

test("Platform Owner creation renders Vietnamese failure and success messages", async ({ page }) => {
  let ownerCommandCount = 0
  await page.addInitScript(() => {
    sessionStorage.setItem("after-four.platform-root-csrf-token", "csrf")
  })
  page.on("dialog", (dialog) => void dialog.accept("123456"))
  await page.route("**/api/v1/**", async (route) => {
    const request = route.request()
    const path = new URL(request.url()).pathname
    if (path === "/api/v1/platform/root/session") {
      await route.fulfill({ json: { session: { root_identity_id: "00000000-0000-4000-8000-000000000001" } } })
      return
    }
    if (path === "/api/v1/platform/administration/owners" && request.method() === "GET") {
      await route.fulfill({ json: { data: { owners: [] } } })
      return
    }
    if (path === "/api/v1/platform/root/step-up/options" || path === "/api/v1/platform/root/step-up/verification") {
      await route.fulfill({ status: 204 })
      return
    }
    if (path === "/api/v1/platform/administration/owners" && request.method() === "POST") {
      ownerCommandCount += 1
      if (ownerCommandCount === 1) {
        await route.fulfill({
          status: 422,
          json: { error: { code: "invalid_input", message: "Owner ID is invalid." } },
        })
      } else {
        await route.fulfill({
          status: 201,
          json: { data: { owner: { id: "owner-1" } } },
        })
      }
      return
    }
    await route.fulfill({ status: 404, json: { error: { code: "not_found", message: "Not found." } } })
  })

  await page.goto("/platform/administration/owners")
  await page.getByLabel("Mã Chủ sở hữu").fill("owner-one")
  await page.getByLabel("Tên Chủ sở hữu").fill("Owner One")
  await page.getByLabel("Email Chủ sở hữu").fill("owner.one@example.test")
  await page.getByLabel("Mật khẩu ban đầu").fill("correct-horse-battery")
  await page.getByLabel("Xác nhận mật khẩu").fill("correct-horse-battery")

  const createOwner = page.getByRole("button", { name: "Tạo Chủ sở hữu với xác minh TOTP" })
  await createOwner.click()
  await expect(page.getByRole("alert")).toContainText("Thông tin không hợp lệ. Vui lòng kiểm tra lại.")
  await expect(page.getByRole("alert")).not.toContainText("Owner ID is invalid.")

  await createOwner.click()
  await expect(page.getByRole("alert")).toContainText("Tạo tài khoản chủ sở hữu thành công. Tài khoản chưa được gán vào thương hiệu.")
})
