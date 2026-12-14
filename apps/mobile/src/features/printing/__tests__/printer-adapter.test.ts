import type { PrintJob } from "@after-four/contracts"

import { FakePrinterAdapter, documentHtml } from "@/features/printing/printer-adapter"

jest.mock("expo-print", () => ({ printAsync: jest.fn() }))

const job: PrintJob = {
  id: "job-1",
  version: 0,
  branchId: "branch-1",
  originalPrintJobId: null,
  sourceKind: "customer_receipt",
  sourceId: "order-1",
  sourceNumber: "AF-001",
  intendedDestination: "receipt_counter",
  document: {
    service_channel: "takeaway",
    items: [{ name: "Cà phê <đặc biệt>", quantity: 1, line_amount: "50000", note: "Ít đường & đá" }],
    total_amount: "50000",
    currency_code: "VND",
  },
  documentFingerprint: "fingerprint",
  reprintReason: null,
  status: "requested",
  latestReason: null,
  requestedAt: "2026-12-14T00:00:00Z",
  submittedAt: null,
  completedAt: null,
}

describe("printer adapter", () => {
  it("escapes backend-controlled receipt fields before rendering HTML", () => {
    const html = documentHtml(job)
    expect(html).toContain("Cà phê &lt;đặc biệt&gt;")
    expect(html).toContain("Ít đường &amp; đá")
    expect(html).not.toContain("<đặc biệt>")
  })

  it("never claims physical confirmation from a fake/system-style result", async () => {
    const result = await new FakePrinterAdapter().print(job)
    expect(result.outcome).toBe("unknown")
    expect(new FakePrinterAdapter().capability().physicalConfirmation).toBe(false)
  })
})
