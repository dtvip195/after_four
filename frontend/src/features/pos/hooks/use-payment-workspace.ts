import { useCallback, useEffect, useRef, useState } from "react"

import { useBrandOperationalAuth } from "@/features/auth/use-brand-operational-auth"
import { useCommandIntent } from "@/features/pos/hooks/use-command-intent"
import {
  approveRefund as approveRefundCommand,
  beginRefundExecution as beginRefundExecutionCommand,
  confirmCash,
  decideReconciliation,
  executeRefund as executeRefundCommand,
  failRefund as failRefundCommand,
  readBankTransferInstructions,
  readPaymentActivity,
  readPaymentRecovery,
  readPaymentStatus,
  recordPaymentEvidence,
  requestRefund as requestRefundCommand,
} from "@/features/pos/payment-api"
import { readPreparationDispatch } from "@/features/pos/preparation-api"
import { ApiError } from "@/lib/api-client"
import { sha256Hex } from "@/features/pos/lib/sha256"
import { OperationEpoch } from "@/lib/operation-epoch"

import type {
  OrderSummary,
  BankTransferInstructions,
  PaymentActivity,
  PaymentRecovery,
  PaymentStatus,
  PreparationDispatch,
} from "@/features/pos/types/operations"
import type { CommandReconciliationDescriptor } from "@/features/pos/lib/command-outcome-store"

type EvidenceSource = "customer-claims" | "bank-observations"
type ReconciliationDecision = "approvals" | "rejections" | "reopenings"

function usePaymentWorkspace(branchId: string, order: OrderSummary) {
  const { commandReady } = useBrandOperationalAuth()
  const [payment, setPayment] = useState<PaymentStatus | null>(null)
  const [bankTransferInstructions, setBankTransferInstructions] =
    useState<BankTransferInstructions | null>(null)
  const [dispatch, setDispatch] = useState<PreparationDispatch | null>(null)
  const [activity, setActivity] = useState<PaymentActivity[]>([])
  const [activityLoading, setActivityLoading] = useState(false)
  const [activityNextCursor, setActivityNextCursor] = useState<string | null>(null)
  const [loading, setLoading] = useState(false)
  const [readError, setReadError] = useState<unknown>(null)
  const [reviewUnavailable, setReviewUnavailable] = useState(false)
  const [recoveryUnavailable, setRecoveryUnavailable] = useState(false)
  const [recovery, setRecovery] = useState<PaymentRecovery | null>(null)
  const { busySlot, commandError, runCommand, unknownOutcome } = useCommandIntent()
  const [evidenceSource, setEvidenceSource] = useState<EvidenceSource>("customer-claims")
  const [amount, setAmount] = useState(order.total.amount)
  const [externalReference, setExternalReference] = useState("")
  const [evidenceDigest, setEvidenceDigest] = useState("")
  const [observedAt, setObservedAt] = useState(() => localDateTimeValue(new Date()))
  const [selectedCaseId, setSelectedCaseId] = useState("")
  const [reasonCode, setReasonCode] = useState("evidence_unverified")
  const [selectedRefundId, setSelectedRefundId] = useState("")
  const [refundAmount, setRefundAmount] = useState(order.total.amount)
  const [failureReason, setFailureReason] = useState("manual_payout_interrupted")
  const [refundEvidenceReference, setRefundEvidenceReference] = useState("")
  const [refundExternalReference, setRefundExternalReference] = useState("")
  const reloadEpoch = useRef(new OperationEpoch())

  const reload = useCallback(async () => {
    const requestEpoch = reloadEpoch.current.begin()
    setLoading(true)
    setReadError(null)
    setReviewUnavailable(false)
    setRecoveryUnavailable(false)
    try {
      const nextPayment = await readPaymentStatus(branchId, order.id)
      if (!reloadEpoch.current.isCurrent(requestEpoch)) return
      setPayment(nextPayment)
      const [dispatchResult, activityResult, recoveryResult, bankTransferResult] = await Promise.allSettled([
        readPreparationDispatch(branchId, order.id),
        readPaymentActivity(branchId, order.id),
        readPaymentRecovery(branchId, order.id),
        readBankTransferInstructions(branchId, order.id),
      ])
      if (!reloadEpoch.current.isCurrent(requestEpoch)) return
      if (dispatchResult.status === "fulfilled") setDispatch(dispatchResult.value)
      else {
        setDispatch(null)
        if (!(dispatchResult.reason instanceof ApiError && dispatchResult.reason.status === 404)) {
          setReadError(dispatchResult.reason)
        }
      }
      if (activityResult.status === "fulfilled") {
        setActivity(activityResult.value.items)
        setActivityNextCursor(activityResult.value.nextCursor)
      }
      else {
        setActivity([])
        setActivityNextCursor(null)
        const forbidden = activityResult.reason instanceof ApiError && activityResult.reason.status === 403
        setReviewUnavailable(forbidden)
        if (!forbidden) setReadError(activityResult.reason)
      }
      if (recoveryResult.status === "fulfilled") {
        setRecovery(recoveryResult.value)
        setSelectedCaseId((current) => selectCurrent(
          current,
          recoveryResult.value.reconciliationCases.map((item) => ({
            id: item.id,
            interventionRequired: item.interventionRequired,
          }))
        ))
        setSelectedRefundId((current) => selectCurrent(
          current,
          recoveryResult.value.refunds.map((item) => ({
            id: item.id,
            interventionRequired: item.interventionRequired,
          }))
        ))
      } else {
        setRecovery(null)
        const forbidden = recoveryResult.reason instanceof ApiError && recoveryResult.reason.status === 403
        setRecoveryUnavailable(forbidden)
        if (!forbidden) setReadError(recoveryResult.reason)
      }
      if (bankTransferResult.status === "fulfilled") {
        setBankTransferInstructions(bankTransferResult.value)
      } else {
        setBankTransferInstructions(null)
        const forbidden = bankTransferResult.reason instanceof ApiError &&
          bankTransferResult.reason.status === 403
        if (!forbidden) setReadError(bankTransferResult.reason)
      }
    } catch (caught: unknown) {
      if (reloadEpoch.current.isCurrent(requestEpoch)) {
        setPayment(null)
        setBankTransferInstructions(null)
        setReadError(caught)
      }
    } finally {
      if (reloadEpoch.current.isCurrent(requestEpoch)) setLoading(false)
    }
  }, [branchId, order.id])

  const loadMoreActivity = useCallback(async () => {
    if (!activityNextCursor) return
    setActivityLoading(true)
    setReadError(null)
    const requestEpoch = reloadEpoch.current.begin()
    try {
      const page = await readPaymentActivity(branchId, order.id, activityNextCursor)
      if (!reloadEpoch.current.isCurrent(requestEpoch)) return
      setActivity((current) => {
        const known = new Set(current.map((item) => `${item.type}:${item.id}`))
        return [...current, ...page.items.filter((item) => !known.has(`${item.type}:${item.id}`))]
      })
      setActivityNextCursor(page.nextCursor)
    } catch (caught: unknown) {
      if (reloadEpoch.current.isCurrent(requestEpoch)) setReadError(caught)
    } finally {
      if (reloadEpoch.current.isCurrent(requestEpoch)) setActivityLoading(false)
    }
  }, [activityNextCursor, branchId, order.id])

  useEffect(() => {
    const epoch = reloadEpoch.current
    queueMicrotask(() => { void reload() })
    return () => epoch.invalidate()
  }, [reload])

  const command = useCallback(async <T,>(
    slot: string,
    fingerprint: string,
    reconciliation: CommandReconciliationDescriptor,
    operation: (key: string) => Promise<T>,
  ) => {
    try {
      return await runCommand(slot, fingerprint, operation, {
        commandLabel: paymentCommandLabel(slot),
        resourceReference: order.orderNumber,
        reconciliation,
      })
    } finally {
      await reload()
    }
  }, [order.orderNumber, reload, runCommand])

  async function confirmCashPayment() {
    try {
      await command(
        "cash",
        order.id,
        paymentReconciliation("payment.cash.confirm", order.id),
        (key) => confirmCash(branchId, order.id, { idempotencyKey: key }),
      )
    } catch { return }
  }

  async function submitEvidence() {
    try {
      const next = await command(
        "evidence",
        JSON.stringify({ evidenceSource, amount, externalReference, evidenceDigest, observedAt }),
        paymentReconciliation(
          evidenceSource === "customer-claims"
            ? "payment.evidence.customer_claim"
            : "payment.evidence.bank_observation",
          order.id,
        ),
        (key) => recordPaymentEvidence(evidenceSource, branchId, order.id, {
          amount,
          currencyCode: "VND",
          externalReference,
          evidenceDigest,
          observedAt: new Date(observedAt).toISOString(),
        }, { idempotencyKey: key })
      )
      setSelectedCaseId(next.id)
    } catch { return }
  }

  async function decideReview(decision: ReconciliationDecision) {
    const reconciliation = recovery?.reconciliationCases.find((item) => item.id === selectedCaseId)
    if (!reconciliation) return
    try {
      const reason = decision === "approvals" ? null : reasonCode
      await command(
        `reconcile-${decision}:${reconciliation.id}`,
        `${reconciliation.id}:${reason ?? "approved"}`,
        {
          operation: reconciliationOperation(decision),
          target: {
            kind: "payment_reconciliation_case",
            order_id: order.id,
            case_id: reconciliation.id,
          },
        },
        (key) => decideReconciliation(decision, branchId, order.id, reconciliation.id, reason, { idempotencyKey: key })
      )
    } catch { return }
  }

  async function requestRefund() {
    try {
      const next = await command(
        "refund-request",
        `${order.id}:${refundAmount}`,
        paymentReconciliation("payment.refund.request", order.id),
        (key) => requestRefundCommand(branchId, order.id, refundAmount, { idempotencyKey: key })
      )
      setRefundEvidenceReference("")
      setRefundExternalReference("")
      setSelectedRefundId(next.id)
    } catch { return }
  }

  async function approveRefund() {
    if (!selectedRefundId) return
    try {
      await command(
        `refund-approve:${selectedRefundId}`,
        selectedRefundId,
        refundReconciliation("payment.refund.approve", order.id, selectedRefundId),
        (key) => approveRefundCommand(branchId, order.id, selectedRefundId, { idempotencyKey: key })
      )
    } catch { return }
  }

  async function executeRefund() {
    if (!selectedRefundId) return
    try {
      const evidenceDigest = await sha256Hex(refundEvidenceReference.trim())
      const canonicalExternalReference = refundExternalReference.trim()
      await command(
        `refund-execute:${selectedRefundId}`,
        `${selectedRefundId}:${evidenceDigest}:${canonicalExternalReference}`,
        refundReconciliation("payment.refund.execute", order.id, selectedRefundId),
        (key) => executeRefundCommand(branchId, order.id, selectedRefundId, {
          evidenceDigest,
          externalReference: canonicalExternalReference || undefined,
        }, { idempotencyKey: key })
      )
      setRefundEvidenceReference("")
      setRefundExternalReference("")
    } catch { return }
  }

  function selectRefund(refundId: string) {
    if (refundId !== selectedRefundId) {
      setRefundEvidenceReference("")
      setRefundExternalReference("")
    }
    setSelectedRefundId(refundId)
  }

  async function beginRefundExecution() {
    if (!selectedRefundId) return
    try {
      await command(
        `refund-execution-intent:${selectedRefundId}`,
        selectedRefundId,
        refundReconciliation("payment.refund.execute", order.id, selectedRefundId),
        (key) => beginRefundExecutionCommand(
          branchId, order.id, selectedRefundId, { idempotencyKey: key }
        )
      )
    } catch { return }
  }

  async function failRefund() {
    if (!selectedRefundId) return
    try {
      await command(
        `refund-fail:${selectedRefundId}`,
        `${selectedRefundId}:${failureReason}`,
        refundReconciliation("payment.refund.fail", order.id, selectedRefundId),
        (key) => failRefundCommand(
          branchId, order.id, selectedRefundId, failureReason, { idempotencyKey: key }
        )
      )
    } catch { return }
  }

  return {
    activity,
    activityLoading,
    activityNextCursor,
    amount,
    bankTransferInstructions,
    busy: busySlot !== null,
    commandError,
    commandReady,
    dispatch,
    evidenceDigest,
    evidenceSource,
    externalReference,
    failureReason,
    loading,
    observedAt,
    payment,
    readError,
    reconciliationCases: recovery?.reconciliationCases ?? [],
    reasonCode,
    refunds: recovery?.refunds ?? [],
    refundAmount,
    refundEvidenceReference,
    refundExternalReference,
    selectedCaseId,
    selectedRefundId,
    reload,
    loadMoreActivity,
    reviewUnavailable,
    recoveryUnavailable,
    unknownOutcome,
    approveRefund,
    beginRefundExecution,
    confirmCashPayment,
    decideReview,
    executeRefund,
    failRefund,
    requestRefund,
    setAmount,
    setEvidenceDigest,
    setEvidenceSource,
    setExternalReference,
    setFailureReason,
    setObservedAt,
    setReasonCode,
    setRefundAmount,
    setRefundEvidenceReference,
    setRefundExternalReference,
    setSelectedCaseId,
    setSelectedRefundId: selectRefund,
    submitEvidence,
  }
}

function selectCurrent(
  current: string,
  items: Array<{ id: string; interventionRequired: boolean }>
) {
  if (items.some((item) => item.id === current)) return current
  return items.find((item) => item.interventionRequired)?.id ?? items[0]?.id ?? ""
}

function localDateTimeValue(date: Date) {
  const offset = date.getTimezoneOffset() * 60_000
  return new Date(date.getTime() - offset).toISOString().slice(0, 16)
}

function paymentCommandLabel(slot: string) {
  if (slot === "cash") return "Xác nhận thanh toán tiền mặt"
  if (slot === "evidence") return "Ghi nhận bằng chứng thanh toán"
  if (slot === "refund-request") return "Yêu cầu hoàn tiền"
  if (slot.startsWith("reconcile-")) return "Quyết định đối chiếu thanh toán"
  if (slot.startsWith("refund-approve:")) return "Phê duyệt hoàn tiền"
  if (slot.startsWith("refund-execute:")) return "Thực hiện hoàn tiền"
  if (slot.startsWith("refund-fail:")) return "Ghi nhận hoàn tiền thất bại"
  if (slot.startsWith("refund-begin:")) return "Bắt đầu thực hiện hoàn tiền"
  return "Thao tác thanh toán"
}

function paymentReconciliation(operation: string, orderId: string): CommandReconciliationDescriptor {
  return { operation, target: { kind: "order", order_id: orderId } }
}

function refundReconciliation(
  operation: string,
  orderId: string,
  refundId: string,
): CommandReconciliationDescriptor {
  return {
    operation,
    target: { kind: "payment_refund", order_id: orderId, refund_id: refundId },
  }
}

function reconciliationOperation(decision: ReconciliationDecision) {
  if (decision === "approvals") return "payment.reconciliation.approve"
  if (decision === "rejections") return "payment.reconciliation.reject"
  return "payment.reconciliation.reopen"
}

export { usePaymentWorkspace }
export type { EvidenceSource, ReconciliationDecision }
