import { posPaneMode, productColumns } from "@/features/pos/pos-layout"

describe("adaptive POS layout", () => {
  it.each([
    [390, "single"],
    [759, "single"],
    [760, "two-pane"],
    [1024, "two-pane"],
  ] as const)("uses %s px as %s", (width, expected) => {
    expect(posPaneMode(width)).toBe(expected)
  })

  it("uses the available pane width rather than device model", () => {
    expect(productColumns(1366, true)).toBe(3)
    expect(productColumns(820, true)).toBe(1)
    expect(productColumns(820, false)).toBe(2)
  })
})
