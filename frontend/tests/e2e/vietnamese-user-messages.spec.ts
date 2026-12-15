import { expect, test } from "@playwright/test"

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
  await page.getByLabel("Owner ID").fill("owner-one")
  await page.getByLabel("Owner name").fill("Owner One")
  await page.getByLabel("Initial password").fill("correct-horse-battery")
  await page.getByLabel("Confirm password").fill("correct-horse-battery")

  const createOwner = page.getByRole("button", { name: "Create Owner with TOTP step-up" })
  await createOwner.click()
  await expect(page.getByRole("alert")).toContainText("Thông tin không hợp lệ. Vui lòng kiểm tra lại.")
  await expect(page.getByRole("alert")).not.toContainText("Owner ID is invalid.")

  await createOwner.click()
  await expect(page.getByRole("alert")).toContainText("Tạo tài khoản Owner thành công. Tài khoản chưa được gán vào Brand.")
})
