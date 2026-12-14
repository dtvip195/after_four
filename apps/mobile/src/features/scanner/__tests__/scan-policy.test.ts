import { ScanDebouncer, parseVariantCode } from "@/features/scanner/scan-policy"

const variantId = "11111111-1111-4111-8111-111111111111"

describe("scanner policy", () => {
  it("accepts only an exact canonical Variant UUID", () => {
    expect(parseVariantCode(` ${variantId.toUpperCase()} `)).toBe(variantId)
    expect(parseVariantCode(`https://example.test/products/${variantId}`)).toBeNull()
    expect(parseVariantCode("0123456789012")).toBeNull()
  })

  it("debounces duplicate scans", () => {
    const scanner = new ScanDebouncer(1_500)
    expect(scanner.decide(variantId, 1_000).kind).toBe("accepted")
    expect(scanner.decide(variantId, 2_000).kind).toBe("duplicate")
    expect(scanner.decide(variantId, 3_000).kind).toBe("accepted")
  })
})
