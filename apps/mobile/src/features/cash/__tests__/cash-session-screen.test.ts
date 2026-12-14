import { canonicalVnd } from "@/features/cash/cash-session-screen"

describe("canonicalVnd", () => {
  it("normalizes display separators without using floating point", () => {
    expect(canonicalVnd("1.250.000")).toBe("1250000")
    expect(canonicalVnd("0")).toBe("0")
  })

  it("treats dots as Vietnamese grouping and rejects negatives or letters", () => {
    expect(canonicalVnd("12.50")).toBe("1250")
    expect(canonicalVnd("-1")).toBeNull()
    expect(canonicalVnd("abc")).toBeNull()
  })
})
