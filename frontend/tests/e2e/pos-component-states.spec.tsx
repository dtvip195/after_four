import { expect, test } from "@playwright/test"
import { renderToStaticMarkup } from "react-dom/server"

import { OperationFeedback } from "../../src/features/pos/components/operation-feedback"
import { OperationalStatusBadge } from "../../src/features/pos/components/operational-status-badge"
import { PaymentActivityCard } from "../../src/features/pos/components/payment-activity-card"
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

test("renders field recovery evidence and retry timing", () => {
  const markup = renderToStaticMarkup(<OperationFeedback error={new ApiError(422, {
    error: {
      message: "Validation failed",
      retryable: true,
      field_errors: [{ path: "data.amount", code: "invalid", message: "must be positive" }],
    },
  }, "8")} />)
  expect(markup).toContain("data.amount")
  expect(markup).toContain("must be positive")
  expect(markup).toContain("sau khoảng 8 giây")
})

test("presents machine statuses as readable, non-color-only labels", () => {
  const markup = renderToStaticMarkup(<OperationalStatusBadge status="fully_paid" />)
  expect(markup).toContain("Đã thanh toán")
  expect(markup).toContain("Trạng thái máy chủ: fully_paid")
})

test("exposes financial activity continuation without revealing raw evidence", () => {
  const markup = renderToStaticMarkup(<PaymentActivityCard
    activity={[{
      id: "activity-1",
      type: "payment_refund_execution",
      occurredAt: "2026-12-06T00:00:00Z",
      status: "succeeded",
      method: "cash_manual",
      actorId: null,
      relatedId: "refund-1",
      failureCode: null,
      amount: { amount: "1000", currency: "VND" },
    }]}
    loading={false}
    nextCursor="cursor-1"
    onLoadMore={() => undefined}
    reviewUnavailable={false}
  />)
  expect(markup).toContain("Thực thi hoàn tiền")
  expect(markup).toContain("Tiền mặt")
  expect(markup).toContain("Tải thêm hoạt động")
  expect(markup).not.toContain("evidence_digest")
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
