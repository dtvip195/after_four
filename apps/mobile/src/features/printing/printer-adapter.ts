import * as Print from "expo-print"

import type { PrintJob } from "@after-four/contracts"

type PrinterCapability = {
  transport: "system_dialog" | "fake"
  physicalConfirmation: boolean
  paperWidthsMm: number[]
  unicodeVietnamese: "os_managed" | "simulated"
}

type PrintResult =
  | { outcome: "unknown"; reason: string }
  | { outcome: "failed"; reason: string }

interface PrinterAdapter {
  capability(): PrinterCapability
  print(job: PrintJob): Promise<PrintResult>
}

function escapeHtml(value: unknown) {
  return String(value ?? "")
    .replaceAll("&", "&amp;")
    .replaceAll("<", "&lt;")
    .replaceAll(">", "&gt;")
    .replaceAll('"', "&quot;")
    .replaceAll("'", "&#039;")
}

function documentHtml(job: PrintJob) {
  const document = job.document
  const rawItems = Array.isArray(document.items) ? document.items : []
  const items = rawItems.map((raw) => {
    const item = typeof raw === "object" && raw !== null && !Array.isArray(raw) ? raw as Record<string, unknown> : {}
    const quantity = typeof item.quantity === "number" ? item.quantity : ""
    const amount = item.line_amount === undefined ? "" : `<span>${escapeHtml(item.line_amount)} VND</span>`
    return `<li><span>${escapeHtml(quantity)} × ${escapeHtml(item.name)}</span>${amount}${item.note ? `<small>${escapeHtml(item.note)}</small>` : ""}</li>`
  }).join("")
  return `<!doctype html><html lang="vi"><head><meta charset="utf-8"><style>
    body{font-family:-apple-system,BlinkMacSystemFont,"Segoe UI",sans-serif;color:#13233a;padding:18px}
    h1{text-align:center;font-size:22px}h2{text-align:center;font-size:18px}ul{list-style:none;padding:0}
    li{display:flex;justify-content:space-between;gap:12px;border-bottom:1px dashed #c8d5e3;padding:8px 0;flex-wrap:wrap}
    small{display:block;width:100%;color:#52647a}.total{font-size:20px;font-weight:700;text-align:right}
  </style></head><body><h1>AFTER FOUR</h1><h2>${escapeHtml(job.sourceNumber)}</h2>
  <p>${escapeHtml(document.service_channel)} ${document.table_reference ? `· ${escapeHtml(document.table_reference)}` : ""}</p>
  <ul>${items}</ul>${document.total_amount === undefined ? "" : `<p class="total">${escapeHtml(document.total_amount)} ${escapeHtml(document.currency_code)}</p>`}
  <p>${escapeHtml(document.captured_at)}</p></body></html>`
}

class SystemPrintAdapter implements PrinterAdapter {
  capability(): PrinterCapability {
    return { transport: "system_dialog", physicalConfirmation: false, paperWidthsMm: [], unicodeVietnamese: "os_managed" }
  }

  async print(job: PrintJob): Promise<PrintResult> {
    try {
      await Print.printAsync({ html: documentHtml(job) })
      return {
        outcome: "unknown",
        reason: "Hệ điều hành đã đóng hộp thoại in nhưng không cung cấp bằng chứng giấy đã in.",
      }
    } catch (caught: unknown) {
      return {
        outcome: "failed",
        reason: caught instanceof Error ? caught.message : "Hộp thoại in không thể hoàn tất.",
      }
    }
  }
}

class FakePrinterAdapter implements PrinterAdapter {
  constructor(private readonly result: PrintResult = { outcome: "unknown", reason: "Kết quả giả lập." }) {}
  capability(): PrinterCapability {
    return { transport: "fake", physicalConfirmation: false, paperWidthsMm: [58, 80], unicodeVietnamese: "simulated" }
  }
  async print(_job: PrintJob) { return this.result }
}

export { FakePrinterAdapter, SystemPrintAdapter, documentHtml, escapeHtml }
export type { PrinterAdapter, PrinterCapability, PrintResult }
