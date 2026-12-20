import { expect, test } from "@playwright/test"
import { messages } from "@after-four/contracts"
import { renderToStaticMarkup } from "react-dom/server"
import { readFileSync } from "node:fs"

import { OperationFeedback } from "../../src/features/pos/components/operation-feedback"
import { OperationalStatusBadge } from "../../src/features/pos/components/operational-status-badge"
import { PaymentActivityCard } from "../../src/features/pos/components/payment-activity-card"
import { BankTransferInstructionsCard } from "../../src/features/pos/components/bank-transfer-instructions-card"
import { PaymentRefundCard } from "../../src/features/pos/components/payment-refund-card"
import {
  validAmount,
  validDigest,
  validEvidenceReference,
  validRefundExecutionEvidence,
} from "../../src/features/pos/lib/payment-input"
import { operationalStatusLabel } from "../../src/lib/operational-status"
import { sha256Hex } from "../../src/features/pos/lib/sha256"
import { ApiError, ApiTransportError } from "../../src/lib/api-client"

import type { Refund, RefundRecovery } from "../../src/features/pos/types/operations"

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

test("renders authorization denial without exposing correlation identifiers", () => {
  const markup = renderToStaticMarkup(<OperationFeedback error={new ApiError(403, {
    error: { message: "Denied", request_id: "request-403" },
  })} />)
  expect(markup).toContain("Máy chủ từ chối quyền")
  expect(markup).not.toContain("request-403")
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
  expect(markup).not.toContain("data.amount")
  expect(markup).toContain(messages.validation.errors.invalid)
  expect(markup).toContain("sau khoảng 8 giây")
})

test("presents machine statuses as readable, non-color-only labels", () => {
  const markup = renderToStaticMarkup(<OperationalStatusBadge status="fully_paid" />)
  expect(markup).toContain("Đã thanh toán")
  expect(markup).toContain("Trạng thái máy chủ: fully_paid")
})

test("does not expose an unknown machine status as a visible identifier", () => {
  expect(operationalStatusLabel("future_internal_status")).toBe("Trạng thái không xác định")
})

test("keeps the remediated operational surfaces free of the reviewed English UI labels", () => {
  const sources = [
    "../../src/app/layout/mobile-navigation.tsx",
    "../../src/features/pos/pages/availability-page.tsx",
    "../../src/features/pos/pages/orders-page.tsx",
    "../../src/features/pos/pages/pos-page.tsx",
  ].map((path) => readFileSync(new URL(path, import.meta.url), "utf8")).join("\n")

  expect(sources).not.toMatch(/Cafe management|Design system|>\s*quote\s*</i)
  expect(sources).not.toMatch(/>\s*Version(?:\s|<)/)
  expect(sources).not.toContain("Chưa có sự kiện stockout")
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

test("validates amounts, digests, and operator-facing refund evidence references", async () => {
  const digest = "a".repeat(64)
  expect(validAmount("1000")).toBe(true)
  expect(validAmount("0")).toBe(false)
  expect(validAmount("1.5")).toBe(false)
  expect(validDigest(digest)).toBe(true)
  expect(validDigest("not-a-digest")).toBe(false)
  expect(validEvidenceReference("cash receipt 123")).toBe(true)
  expect(validEvidenceReference("  ")).toBe(false)
  expect(validRefundExecutionEvidence(refund("cash_manual"), "cash receipt 123", "")).toBe(true)
  expect(validRefundExecutionEvidence(refund("bank_transfer_manual"), "bank proof", "  ")).toBe(false)
  expect(validRefundExecutionEvidence(refund("bank_transfer_manual"), "bank proof", "bank-ref")).toBe(true)
  expect(validRefundExecutionEvidence(null, "bank proof", "bank-ref")).toBe(false)
  expect(await sha256Hex("refund evidence")).toBe(
    "55e9a503070822b1d7ffbf9485e16d873f3bff3cf4de6a348ad191dc470073aa"
  )
})

test("separates manual refund intent from evidence-backed payout confirmation", () => {
  const approved = refundRecovery("approved")
  const approvedMarkup = renderToStaticMarkup(<PaymentRefundCard
    {...refundCardProps(approved)}
  />)
  expect(approvedMarkup).toContain("Bắt đầu thực thi")
  expect(approvedMarkup).not.toContain("Xác nhận đã hoàn tiền")

  const pending = refundRecovery("execution_pending")
  const pendingMarkup = renderToStaticMarkup(<PaymentRefundCard
    {...refundCardProps(pending)}
    evidenceReference="cash receipt 123"
  />)
  expect(pendingMarkup).toContain("Xác nhận đã hoàn tiền")
  expect(pendingMarkup).toContain("Chỉ xác nhận sau khi tiền đã thực sự được hoàn")
  expect(pendingMarkup).toContain("Tham chiếu bằng chứng đã hoàn")
  expect(pendingMarkup).not.toContain("SHA-256")
  expect(pendingMarkup).not.toContain(">Bắt đầu thực thi<")
})

test("shows only server-authorized bank instructions and never presents a claim as settlement", () => {
  const readyMarkup = renderToStaticMarkup(<BankTransferInstructionsCard instructions={{
    orderId: "order-1",
    orderNumber: "AF-000123",
    state: "ready",
    amount: { amount: "85000", currency: "VND" },
    transferReference: "AF-000123",
    beneficiary: {
      bankName: "Test Bank",
      accountHolder: "TEST BENEFICIARY",
      accountNumber: "000011112222",
    },
  }} />)
  expect(readyMarkup).toContain("TEST BENEFICIARY")
  expect(readyMarkup).toContain("AF-000123")
  expect(readyMarkup).toContain("không xác nhận rằng tiền đã vào tài khoản")

  const missingMarkup = renderToStaticMarkup(<BankTransferInstructionsCard instructions={{
    orderId: "order-1",
    orderNumber: "AF-000123",
    state: "configuration_required",
    amount: { amount: "85000", currency: "VND" },
    transferReference: "AF-000123",
    beneficiary: null,
  }} />)
  expect(missingMarkup).toContain("Chưa có cấu hình thụ hưởng được phê duyệt")
  expect(missingMarkup).not.toContain("000011112222")
})

function refundRecovery(status: RefundRecovery["status"]): RefundRecovery {
  return {
    id: "refund-recovery-1",
    requestedAt: "2026-12-06T00:00:00Z",
    requestedByActorId: "actor-1",
    amount: { amount: "1000", currency: "VND" },
    method: "cash_manual",
    status,
    approvedAt: "2026-12-06T00:01:00Z",
    approvedByActorId: "owner-1",
    executionAttempts: [],
    latestFailureCode: null,
    availableActions: ["execute"],
    interventionRequired: status !== "succeeded",
  }
}

function refundCardProps(refundItem: RefundRecovery) {
  return {
    busy: false,
    commandReady: true,
    evidenceReference: "",
    externalReference: "",
    failureReason: "manual_payout_interrupted",
    recoveryUnavailable: false,
    onApprove: () => undefined,
    onBeginExecution: () => undefined,
    onConfirmExecution: () => undefined,
    onEvidenceReference: () => undefined,
    onExternalReference: () => undefined,
    onFail: () => undefined,
    onFailureReason: () => undefined,
    onRefundAmount: () => undefined,
    onSelectRefund: () => undefined,
    onRequest: () => undefined,
    refunds: [refundItem],
    refundAmount: "1000",
    selectedRefundId: refundItem.id,
  }
}
