import { expect, test } from "@playwright/test"
import { renderToStaticMarkup } from "react-dom/server"

import { OperationFeedback } from "../../src/features/pos/components/operation-feedback"
import { validAmount, validDigest, validExecutionEvidence } from "../../src/features/pos/lib/payment-input"
import { ApiError, ApiTransportError } from "../../src/lib/api-client"

import type { Refund } from "../../src/features/pos/types/operations"

function refund(method: string): Refund {
  return {
    id: "refund-1",
    orderId: "order-1",
    paymentId: "payment-1",
    status: "approved",
    method,
    amount: { amount: "1000", currency: "VND" },
    requestedAt: "2026-12-06T00:00:00Z",
    approvedAt: "2026-12-06T00:01:00Z",
    succeededAt: null,
    latestFailureCode: null,
  }
}

test("renders authorization denial with correlation evidence", () => {
  const markup = renderToStaticMarkup(<OperationFeedback error={new ApiError(403, {
    error: { message: "Denied", request_id: "request-403" },
  })} />)
  expect(markup).toContain("Máy chủ từ chối quyền")
  expect(markup).toContain("Request ID: request-403")
})

test("renders an explicit unknown-outcome state for transport failures", () => {
  const markup = renderToStaticMarkup(<OperationFeedback error={new ApiTransportError()} />)
  expect(markup).toContain("Chưa xác định kết quả")
  expect(markup).toContain("kiểm tra trạng thái trước khi thử lại")
})

test("validates amounts, digests, and method-specific refund evidence", () => {
  const digest = "a".repeat(64)
  expect(validAmount("1000")).toBe(true)
  expect(validAmount("0")).toBe(false)
  expect(validAmount("1.5")).toBe(false)
  expect(validDigest(digest)).toBe(true)
  expect(validDigest("not-a-digest")).toBe(false)
  expect(validExecutionEvidence(refund("cash_manual"), digest, "")).toBe(true)
  expect(validExecutionEvidence(refund("bank_transfer_manual"), digest, "  ")).toBe(false)
  expect(validExecutionEvidence(refund("bank_transfer_manual"), digest, "bank-ref")).toBe(true)
  expect(validExecutionEvidence(null, digest, "bank-ref")).toBe(false)
})
