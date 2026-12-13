import type { Money } from "@/features/pos/types/operations"

type DailyClosingBlocker = {
  code: string
  count: number
}

type DailyClosingSourceReferences = {
  successfulPaymentAttemptIds: string[]
  successfulRefundIds: string[]
  cashSessionIds: string[]
  cashMovementIds: string[]
  cancellationCaseIds: string[]
  remakeIds: string[]
}

type DailyClosingSourceCounts = {
  successfulPaymentAttempts: number
  successfulRefunds: number
  cashSessions: number
  cashMovements: number
  cancellationCases: number
  remakes: number
}

type DailyClosingTotals = {
  grossSettledSales: Money
  successfulRefunds: Money
  netSettledSales: Money
  cashReceipts: Money
  verifiedBankReceipts: Money
  cashRefundPayouts: Money
  bankRefundPayouts: Money
  cashMovementReceipts: Money
  cashMovementRefunds: Money
  cashTopUps: Money
  drawerClosingExpected: Money
  drawerClosingActual: Money
  drawerVariance: Money
  unpaidCancellations: number
  paidCancellations: number
  remakes: number
  completedRemakes: number
}

type DailyClosingReport = {
  id: string
  operatingDay: string
  revision: number
  reportKind: "provisional" | "final" | "correction"
  timezoneName: string
  cutoffMinutes: number
  windowStart: string
  windowEnd: string
  sourceCutoff: string
  sourceReferences: DailyClosingSourceReferences
  sourceCounts: DailyClosingSourceCounts
  totals: DailyClosingTotals
  blockers: DailyClosingBlocker[]
  sourceRevisionDigest: string
  sourceFingerprint: string
  preparedByActorId: string
  finalizedByActorId: string | null
  supersedesReportId: string | null
  createdAt: string
}

type DailyClosingSnapshot = {
  latest: DailyClosingReport | null
  history: DailyClosingReport[]
  replayed: boolean
}

export type {
  DailyClosingBlocker,
  DailyClosingReport,
  DailyClosingSnapshot,
  DailyClosingSourceCounts,
  DailyClosingSourceReferences,
  DailyClosingTotals,
}
