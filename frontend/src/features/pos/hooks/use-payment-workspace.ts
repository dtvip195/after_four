import { useCallback, useEffect, useState } from "react"

import { useAuth } from "@/features/auth/auth-context"
import { useCommandIntent } from "@/features/pos/hooks/use-command-intent"
import {
  approveRefund as approveRefundCommand,
  confirmCash,
  decideReconciliation,
  executeRefund as executeRefundCommand,
  failRefund as failRefundCommand,
  readPaymentActivity,
  readPaymentStatus,
  recordPaymentEvidence,
  requestRefund as requestRefundCommand,
} from "@/features/pos/payment-api"
import { readPreparationDispatch } from "@/features/pos/preparation-api"
import { ApiError } from "@/lib/api-client"

import type {
  OrderSummary,
  PaymentActivity,
  PaymentStatus,
  PreparationDispatch,
  ReconciliationCase,
  Refund,
} from "@/features/pos/types/operations"

type EvidenceSource = "customer-claims" | "bank-observations"
type ReconciliationDecision = "approvals" | "rejections" | "reopenings"

function usePaymentWorkspace(branchId: string, order: OrderSummary) {
  const { commandReady } = useAuth()
  const [payment, setPayment] = useState<PaymentStatus | null>(null)
  const [dispatch, setDispatch] = useState<PreparationDispatch | null>(null)
  const [activity, setActivity] = useState<PaymentActivity[]>([])
  const [activityLoading, setActivityLoading] = useState(false)
  const [activityNextCursor, setActivityNextCursor] = useState<string | null>(null)
  const [loading, setLoading] = useState(false)
  const [readError, setReadError] = useState<unknown>(null)
  const [reviewUnavailable, setReviewUnavailable] = useState(false)
  const { busySlot, commandError, runCommand, unknownOutcome } = useCommandIntent()
  const [evidenceSource, setEvidenceSource] = useState<EvidenceSource>("customer-claims")
  const [amount, setAmount] = useState(order.total.amount)
  const [externalReference, setExternalReference] = useState("")
  const [evidenceDigest, setEvidenceDigest] = useState("")
  const [observedAt, setObservedAt] = useState(() => localDateTimeValue(new Date()))
  const [reconciliation, setReconciliation] = useState<ReconciliationCase | null>(null)
  const [reasonCode, setReasonCode] = useState("operator_review")
  const [refund, setRefund] = useState<Refund | null>(null)
  const [refundId, setRefundId] = useState("")
  const [refundAmount, setRefundAmount] = useState(order.total.amount)
  const [failureReason, setFailureReason] = useState("manual_execution_failed")

  const reload = useCallback(async () => {
    setLoading(true)
    setReadError(null)
    setReviewUnavailable(false)
    try {
      setPayment(await readPaymentStatus(branchId, order.id))
      const [dispatchResult, activityResult] = await Promise.allSettled([
        readPreparationDispatch(branchId, order.id),
        readPaymentActivity(branchId, order.id),
      ])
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
    } catch (caught: unknown) {
      setPayment(null)
      setReadError(caught)
    } finally {
      setLoading(false)
    }
  }, [branchId, order.id])

  const loadMoreActivity = useCallback(async () => {
    if (!activityNextCursor) return
    setActivityLoading(true)
    setReadError(null)
    try {
      const page = await readPaymentActivity(branchId, order.id, activityNextCursor)
      setActivity((current) => {
        const known = new Set(current.map((item) => `${item.type}:${item.id}`))
        return [...current, ...page.items.filter((item) => !known.has(`${item.type}:${item.id}`))]
      })
      setActivityNextCursor(page.nextCursor)
    } catch (caught: unknown) {
      setReadError(caught)
    } finally {
      setActivityLoading(false)
    }
  }, [activityNextCursor, branchId, order.id])

  useEffect(() => {
    queueMicrotask(() => { void reload() })
  }, [reload])

  const command = useCallback(async <T,>(slot: string, fingerprint: string, operation: (key: string) => Promise<T>) => {
    const result = await runCommand(slot, fingerprint, operation)
    await reload()
    return result
  }, [reload, runCommand])

  async function confirmCashPayment() {
    try {
      await command("cash", order.id, (key) => confirmCash(branchId, order.id, { idempotencyKey: key }))
    } catch { return }
  }

  async function submitEvidence() {
    try {
      const next = await command(
        "evidence",
        JSON.stringify({ evidenceSource, amount, externalReference, evidenceDigest, observedAt }),
        (key) => recordPaymentEvidence(evidenceSource, branchId, order.id, {
          amount,
          currencyCode: "VND",
          externalReference,
          evidenceDigest,
          observedAt: new Date(observedAt).toISOString(),
        }, { idempotencyKey: key })
      )
      setReconciliation(next)
    } catch { return }
  }

  async function decideReview(decision: ReconciliationDecision) {
    if (!reconciliation) return
    try {
      const reason = decision === "approvals" ? null : reasonCode
      const next = await command(
        `reconcile-${decision}`,
        `${reconciliation.id}:${reason ?? "approved"}`,
        (key) => decideReconciliation(decision, branchId, order.id, reconciliation.id, reason, { idempotencyKey: key })
      )
      setReconciliation(next)
    } catch { return }
  }

  async function requestRefund() {
    try {
      const next = await command(
        "refund-request",
        `${order.id}:${refundAmount}`,
        (key) => requestRefundCommand(branchId, order.id, refundAmount, { idempotencyKey: key })
      )
      setRefund(next)
      setRefundId(next.id)
    } catch { return }
  }

  async function approveRefund() {
    if (!refundId) return
    try {
      setRefund(await command(
        "refund-approve",
        refundId,
        (key) => approveRefundCommand(branchId, order.id, refundId, { idempotencyKey: key })
      ))
    } catch { return }
  }

  async function executeRefund() {
    if (!refundId) return
    try {
      setRefund(await command(
        "refund-execute",
        `${refundId}:${evidenceDigest}:${externalReference}`,
        (key) => executeRefundCommand(branchId, order.id, refundId, {
          evidenceDigest: evidenceDigest || undefined,
          externalReference: externalReference || undefined,
        }, { idempotencyKey: key })
      ))
    } catch { return }
  }

  async function failRefund() {
    if (!refundId) return
    try {
      setRefund(await command(
        "refund-fail",
        `${refundId}:${failureReason}`,
        (key) => failRefundCommand(branchId, order.id, refundId, failureReason, { idempotencyKey: key })
      ))
    } catch { return }
  }

  return {
    activity,
    activityLoading,
    activityNextCursor,
    amount,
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
    reconciliation,
    reasonCode,
    refund,
    refundAmount,
    refundId,
    reload,
    loadMoreActivity,
    reviewUnavailable,
    unknownOutcome,
    approveRefund,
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
    setRefundId,
    submitEvidence,
  }
}

function localDateTimeValue(date: Date) {
  const offset = date.getTimezoneOffset() * 60_000
  return new Date(date.getTime() - offset).toISOString().slice(0, 16)
}

export { usePaymentWorkspace }
export type { EvidenceSource, ReconciliationDecision }
