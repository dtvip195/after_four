import { expect, test, type Locator } from "@playwright/test"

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

async function renderedColors(control: Locator) {
  return control.evaluate((element) => {
    function pixels(color: string) {
      const canvas = document.createElement("canvas")
      canvas.width = 1
      canvas.height = 1
      const context = canvas.getContext("2d", { willReadFrequently: true })!
      context.fillStyle = color
      context.fillRect(0, 0, 1, 1)
      return Array.from(context.getImageData(0, 0, 1, 1).data)
    }

    let surface: Element | null = element
    const layers: number[][] = []
    while (surface) {
      layers.push(pixels(getComputedStyle(surface).backgroundColor))
      surface = surface.parentElement
    }
    const background = layers.reverse().reduce((under, over) => {
      const alpha = over[3] / 255
      return [
        Math.round(over[0] * alpha + under[0] * (1 - alpha)),
        Math.round(over[1] * alpha + under[1] * (1 - alpha)),
        Math.round(over[2] * alpha + under[2] * (1 - alpha)),
        255,
      ]
    }, [255, 255, 255, 255])

    return {
      foreground: pixels(getComputedStyle(element).color).slice(0, 3),
      background: background.slice(0, 3),
    }
  })
}

test("shared button variants remain visible, focusable, and responsive", async ({ page }) => {
  await page.route("**/api/v1/**", async (route) => {
    const path = new URL(route.request().url()).pathname
    if (path === "/api/v1/auth/session-availability") return route.fulfill({ json: { kind: "workforce" } })
    if (path === "/api/v1/auth/session") {
      await route.fulfill({ json: { session: {
        user_id: "00000000-0000-4000-8000-000000000002",
        brand_id: "00000000-0000-4000-8000-000000000003",
        branch_id: null,
        workforce_branch_membership_id: null,
        role_key: null,
        effective_capabilities: [],
      } } })
      return
    }
    await route.fulfill({ status: 401, json: { error: { code: "authentication_required" } } })
  })
  await page.goto("/design-system#buttons")

  for (const name of ["Chính", "Phụ", "Có viền", "Trong suốt", "Nguy hiểm"]) {
    const control = page.getByRole("button", { name, exact: true })
    await expect(control).toBeVisible()
    const normal = await renderedColors(control)
    expect(contrastRatio(normal.foreground, normal.background), `${name} normal contrast`).toBeGreaterThanOrEqual(4.5)

    await control.hover()
    const hovered = await renderedColors(control)
    expect(contrastRatio(hovered.foreground, hovered.background), `${name} hover contrast`).toBeGreaterThanOrEqual(4.5)

    await control.focus()
    await expect(control).toBeFocused()
    await expect.poll(() => control.evaluate((element) => getComputedStyle(element).boxShadow)).not.toBe("none")
  }

  const disabled = page.getByRole("button", { name: "Đã vô hiệu hóa", exact: true })
  await expect(disabled).toBeVisible()
  await expect(disabled).toBeDisabled()
  await expect(disabled).toHaveCSS("opacity", "0.7")

  await page.setViewportSize({ width: 390, height: 844 })
  for (const name of ["Chính", "Phụ", "Có viền", "Trong suốt", "Nguy hiểm"]) {
    const bounds = await page.getByRole("button", { name, exact: true }).boundingBox()
    expect(bounds).not.toBeNull()
    expect(bounds!.x).toBeGreaterThanOrEqual(0)
    expect(bounds!.x + bounds!.width).toBeLessThanOrEqual(390)
  }
})
