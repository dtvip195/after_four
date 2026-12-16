import { expect, test } from "@playwright/test"

test("client-side navigation cannot cross the compiled application plane", async ({ page }, testInfo) => {
  if (testInfo.project.name === "public-plane") {
    await page.goto("/sign-in")
    await expect(page.getByRole("heading", { name: "Đăng nhập vận hành" })).toBeVisible()
    await page.evaluate(() => {
      window.history.pushState({}, "", "/platform/sign-in")
      window.dispatchEvent(new PopStateEvent("popstate"))
    })
    await expect(page).toHaveURL(/\/sign-in$/)
    await expect(page.getByText("Platform Root", { exact: true })).toHaveCount(0)
    return
  }

  await page.goto("/platform/sign-in")
  await expect(page.getByText("Platform Root", { exact: true })).toBeVisible()
  await page.evaluate(() => {
    window.history.pushState({}, "", "/sign-in")
    window.dispatchEvent(new PopStateEvent("popstate"))
  })
  await expect(page).toHaveURL(/\/platform\/sign-in$/)
  await expect(page.getByRole("heading", { name: "Đăng nhập vận hành" })).toHaveCount(0)
})

test("public invitation pages consume a secret fragment and clear browser history", async ({ page }, testInfo) => {
  test.skip(testInfo.project.name !== "public-plane")

  await page.goto("/workforce/invitation#token=fragment-secret")
  await expect(page.getByLabel("Invitation token")).toHaveValue("fragment-secret")
  await expect(page).toHaveURL(/\/workforce\/invitation$/)

  await page.goto("/workforce/invitation?token=query-secret")
  await expect(page.getByLabel("Invitation token")).toHaveValue("query-secret")
  await expect(page).toHaveURL(/\/workforce\/invitation$/)
})
