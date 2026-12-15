import { expect, test } from "@playwright/test"

const rootId = "00000000-0000-4000-8000-000000000001"
const brandId = "00000000-0000-4000-8000-00000000000a"

function relativeLuminance(rgb: number[]) {
  const [red, green, blue] = rgb.map((channel) => {
    const value = channel / 255
    return value <= 0.04045 ? value / 12.92 : ((value + 0.055) / 1.055) ** 2.4
  })

  return 0.2126 * red + 0.7152 * green + 0.0722 * blue
}

function contrastRatio(foreground: number[], background: number[]) {
  const lighter = Math.max(relativeLuminance(foreground), relativeLuminance(background))
  const darker = Math.min(relativeLuminance(foreground), relativeLuminance(background))
  return (lighter + 0.05) / (darker + 0.05)
}

function rgbChannels(color: string) {
  const channels = color.match(/[\d.]+/g)?.slice(0, 3).map(Number)
  if (!channels || channels.length !== 3) throw new Error(`Unsupported computed color: ${color}`)
  return channels
}

test("Platform Brand administration exposes no Organization or Branch authority", async ({ page }) => {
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
    if (path === "/api/v1/platform/administration/brands") {
      await route.fulfill({ json: { data: { brands: [
        { id: brandId, name: "Brand A", slug: "brand-a", status: "active" },
      ] } } })
      return
    }
    if (path === `/api/v1/platform/administration/brands/${brandId}`) {
      await route.fulfill({ json: { data: {
        brand: { id: brandId, name: "Brand A", slug: "brand-a", status: "active" },
        owner_assignments: [], available_owners: [],
        historical_organizations: [], historical_memberships: [],
      } } })
      return
    }
    await route.fulfill({ status: 404, json: { error: { code: "not_found" } } })
  })

  await page.goto("/platform/administration/brands")
  await expect(page.getByText("A Brand is created without an Organization, Owner, or Branch.")).toBeVisible()
  await expect(page.getByRole("link", { name: "Organizations" })).toHaveCount(0)
  await expect(page.getByRole("button", { name: /Create Branch/ })).toHaveCount(0)
  await expect(page.getByText("Brand Detail → Owner assignment", { exact: true })).toBeVisible()
})

test("Platform administration outline actions keep readable contrast on the dark shell", async ({ page }) => {
  let ownerRequests = 0
  let blockRefresh = false
  let releaseRefresh: (() => void) | undefined
  await page.addInitScript(() => {
    sessionStorage.setItem("after-four.platform-root-csrf-token", "csrf")
  })
  await page.route("**/api/v1/**", async (route) => {
    const path = new URL(route.request().url()).pathname
    if (path === "/api/v1/platform/root/session") {
      await route.fulfill({ json: { session: { root_identity_id: rootId } } })
      return
    }
    if (path === "/api/v1/platform/administration/owners") {
      ownerRequests += 1
      if (blockRefresh) await new Promise<void>((resolve) => { releaseRefresh = resolve })
      await route.fulfill({ json: { data: { owners: [] } } })
      return
    }
    await route.fulfill({ status: 401, json: { error: { code: "authentication_required" } } })
  })

  await page.goto("/platform/administration/owners")
  const refresh = page.getByRole("button", { name: "Refresh" })
  await expect(refresh).toBeVisible()
  await expect(refresh).toBeEnabled()

  const colors = await refresh.evaluate((element) => {
    const style = getComputedStyle(element)
    const semanticProbe = document.createElement("span")
    semanticProbe.className = "text-foreground"
    document.body.append(semanticProbe)
    const semanticForeground = getComputedStyle(semanticProbe).color
    semanticProbe.remove()
    return { foreground: style.color, background: style.backgroundColor, semanticForeground }
  })

  expect(colors.foreground).toBe(colors.semanticForeground)
  expect(
    contrastRatio(rgbChannels(colors.foreground), rgbChannels(colors.background)),
    `Refresh contrast for ${colors.foreground} on ${colors.background}`,
  ).toBeGreaterThanOrEqual(4.5)

  const bounds = await refresh.boundingBox()
  expect(bounds?.height).toBeGreaterThanOrEqual(44)
  for (const label of ["Owner ID", "Owner name", "Initial password", "Confirm password"]) {
    expect((await page.getByLabel(label).boundingBox())?.height).toBeGreaterThanOrEqual(40)
  }
  expect((await page.getByRole("button", { name: "Create Owner with TOTP step-up" }).boundingBox())?.height)
    .toBeGreaterThanOrEqual(44)
  await refresh.focus()
  await expect(refresh).toBeFocused()
  await expect.poll(() => refresh.evaluate((element) => getComputedStyle(element).boxShadow)).not.toBe("none")

  const requestsBeforeRefresh = ownerRequests
  blockRefresh = true
  await refresh.click()
  await expect(refresh).toBeDisabled()
  await expect(refresh).toHaveCSS("opacity", "0.7")
  expect(ownerRequests).toBeGreaterThan(requestsBeforeRefresh)
  const requestsWhileDisabled = ownerRequests
  await refresh.evaluate((element) => element.click())
  expect(ownerRequests).toBe(requestsWhileDisabled)
  releaseRefresh?.()
  await expect(refresh).toBeEnabled()

  for (const viewport of [{ width: 768, height: 1024 }, { width: 390, height: 844 }]) {
    await page.setViewportSize(viewport)
    const responsiveBounds = await refresh.boundingBox()
    expect(responsiveBounds).not.toBeNull()
    expect(responsiveBounds!.x).toBeGreaterThanOrEqual(0)
    expect(responsiveBounds!.x + responsiveBounds!.width).toBeLessThanOrEqual(viewport.width)
  }
})
