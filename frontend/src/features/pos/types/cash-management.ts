import type { Money } from "@/features/pos/types/operations"

type CashSessionStatus = "open" | "counting" | "discrepancy_review" | "handover_pending" | "closed"

type CashHandover = {
  id: string
  incomingActorId: string
  actual: Money
  variance: Money
  requestedAt: string
}

type CashSession = {
  id: string
  branchId: string
  operatingDay: string
  sequence: number
  status: CashSessionStatus
  custodianActorId: string
  openingExpected: Money
  openingCounted: Money
  expectedCash: Money
  closingCounted: Money | null
  variance: Money | null
  countReason: string | null
  discrepancyDisposition: string | null
  forcedClose: boolean
  forcedCloseReason: string | null
  movementCount: number
  pendingHandover: CashHandover | null
  openedAt: string
  countedAt: string | null
  closedAt: string | null
}

type CashMovementAuthorization = {
  id: string
  cashSessionId: string
  movementType: "top_up" | "correction"
  direction: -1 | 1
  amount: Money
  sourceClassification: string
  reason: string
  status: "approved" | "executed"
  approvedByActorId: string
  executedByActorId: string | null
  approvedAt: string
  executedAt: string | null
}

export type { CashHandover, CashMovementAuthorization, CashSession, CashSessionStatus }
