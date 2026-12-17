import { expect, test } from "@playwright/test"
import { messages } from "@after-four/contracts"

const rootId = "00000000-0000-4000-8000-000000000001"
const ownerId = "00000000-0000-4000-8000-000000000003"

test("Root creates an independent Owner account without assigning Brand authority", async ({ page }) => {
  let created = false
  let createRequests = 0
  await page.addInitScript(() => {
    sessionStorage.setItem("after-four.platform-root-csrf-token", "csrf")
  })
  await page.route("**/api/v1/**", async (route) => {
    const path = new URL(route.request().url()).pathname
    if (path === "/api/v1/platform/root/session") {
      await route.fulfill({ json: { session: { root_identity_id: rootId } } })
      return
    }
    if (path === "/api/v1/owner/session" || path === "/api/v1/auth/session") {
      await route.fulfill({ status: 401, json: { error: { code: "authentication_required" } } })
      return
    }
    if (path === "/api/v1/platform/root/step-up/options") {
      expect(route.request().postDataJSON()).toEqual({ action_code: "platform.owner.create" })
      await route.fulfill({ json: { authentication_method: "totp" } })
      return
    }
    if (path === "/api/v1/platform/root/step-up/verification") {
      expect(route.request().postDataJSON()).toEqual({ action_code: "platform.owner.create", totp_code: "123456" })
      await route.fulfill({ json: { verified: true } })
      return
    }
    if (path === "/api/v1/platform/administration/owners" && route.request().method() === "POST") {
      createRequests += 1
      expect(route.request().postDataJSON()).toEqual({
        owner_id: "owner.one", owner_name: "Owner One",
        email: "owner.one@example.test",
        password: "Owner password 2026!", password_confirmation: "Owner password 2026!",
      })
      created = true
      await route.fulfill({ status: 201, json: { data: { owner: {
        id: ownerId, owner_id: "owner.one", display_name: "Owner One", status: "active", assignment: null,
      } } } })
      return
    }
    if (path === "/api/v1/platform/administration/owners") {
      await route.fulfill({ json: { data: { owners: created ? [
        { id: ownerId, owner_id: "owner.one", display_name: "Owner One", status: "active", assignment: null },
      ] : [] } } })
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
  page.once("dialog", (dialog) => dialog.accept("123456"))
  await page.getByRole("button", { name: "Tạo Chủ sở hữu với xác minh TOTP" }).click()

  await expect(page.getByRole("alert").filter({ hasText: messages.owner.success.created })).toBeVisible()
  await expect(page.getByText("Owner One", { exact: true })).toBeVisible()
  await expect(page.getByText("Chưa phân công", { exact: true })).toBeVisible()
  await expect(page.getByText(/invitation token/i)).toHaveCount(0)
  expect(createRequests).toBe(1)
})
