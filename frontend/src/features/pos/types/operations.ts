type Money = { amount: string; currency: string }

type OrderItem = {
  id: string
  category: { id: string; name: string }
  product: { id: string; name: string }
  variant: { id: string; name: string }
  modifiers: unknown
  quantity: number
  unitPrice: Money
  lineTotal: Money
  note: string | null
  confirmedAt: string | null
}

type OrderOperation = {
  id: string
  version: number
  branchId: string
  orderNumber: string
  channel: string
  tableReference: string | null
  status: string
  total: Money
  grossTotal: Money
  loyaltyRedemption: Money
  customerId: string | null
  items: OrderItem[]
  confirmedAt: string | null
  paymentExpiresAt: string | null
  createdAt: string
  updatedAt: string
}

type OrderSummary = Omit<OrderOperation, "version" | "items" | "confirmedAt" | "paymentExpiresAt" | "grossTotal" | "loyaltyRedemption" | "customerId">

type PaymentStatus = {
  id: string
  orderId: string
  fundingStatus: string
  attemptActivity: string
  amounts: { target: Money; successful: Money; refunded: Money }
  fullySettledAt: string | null
  updatedAt: string
}

type BankTransferInstructions = {
  orderId: string
  orderNumber: string
  state: "ready" | "configuration_required" | "payment_already_settled" | "order_not_eligible"
  amount: Money
  transferReference: string
  qrPayload: string | null
  beneficiary: {
    bankName: string
    accountHolder: string
    accountNumber: string
  } | null
}

type Settlement = {
  id: string
  orderId: string
  method: string
  fundingStatus: string
  attemptActivity: string
  amount: Money
  attemptStatus: string
  fullySettledAt: string | null
  preparationStatus: string | null
  reviewStatus: string | null
}

type ReconciliationCase = {
  id: string
  orderId: string
  paymentId: string
  status: string
  classification: string
  evidence: { id: string; sourceType: string; amount: Money; observedAt: string }
  openedAt: string
  resolvedAt: string | null
}

type Refund = {
  id: string
  orderId: string
  paymentId: string
  status: string
  method: string
  amount: Money
  requestedAt: string
  approvedAt: string | null
  succeededAt: string | null
  latestFailureCode: string | null
}

type ReconciliationSourceType = "customer_claim" | "bank_observation"
type ReconciliationClassification =
  | "claim_only"
  | "unmatched"
  | "underpayment"
  | "exact"
  | "overpayment"
  | "duplicate"
  | "conflict"
type ReconciliationRecoveryStatus = "open" | "approved" | "rejected"
type ReconciliationDecisionOutcome = "approved" | "rejected" | "reopened"
type ReconciliationRecoveryAction = "approve" | "reject" | "reopen"
type RefundMethod = "cash_manual" | "bank_transfer_manual" | "provider"
type RefundRecoveryStatus = "requested" | "approved" | "execution_pending" | "failed" | "succeeded"
type RefundExecutionOutcome = "pending" | "failed" | "succeeded"
type RefundRecoveryAction = "approve" | "execute"

type PaymentRecoveryEvidence = {
  id: string
  recordedAt: string
  sourceType: ReconciliationSourceType
  classification: ReconciliationClassification
  amount: Money
  actorId: string
}

type PaymentRecoveryDecision = {
  id: string
  decidedAt: string
  outcome: ReconciliationDecisionOutcome
  actorId: string
}

type ReconciliationCaseRecovery = {
  id: string
  status: ReconciliationRecoveryStatus
  classification: ReconciliationClassification
  evidence: PaymentRecoveryEvidence
  decisions: PaymentRecoveryDecision[]
  availableActions: ReconciliationRecoveryAction[]
  interventionRequired: boolean
}

type RefundExecutionRecovery = {
  id: string
  executedAt: string
  outcome: RefundExecutionOutcome
  method: RefundMethod
  failureCode: string | null
  actorId: string
}

type RefundRecovery = {
  id: string
  requestedAt: string
  requestedByActorId: string
  amount: Money
  method: RefundMethod
  status: RefundRecoveryStatus
  approvedAt: string | null
  approvedByActorId: string | null
  executionAttempts: RefundExecutionRecovery[]
  latestFailureCode: string | null
  availableActions: RefundRecoveryAction[]
  interventionRequired: boolean
}

type PaymentRecovery = {
  orderId: string
  recoveredAt: string
  complete: boolean
  reconciliationCases: ReconciliationCaseRecovery[]
  refunds: RefundRecovery[]
}

type PaymentActivity = {
  id: string
  type: string
  occurredAt: string
  status: string | null
  method: string | null
  actorId: string | null
  relatedId: string | null
  failureCode: string | null
  amount: Money | null
}

type PreparationDispatch = {
  id: string
  orderId: string
  branchId: string
  status: string
  requestedAt: string
  dispatchedAt: string | null
  updatedAt: string
}

type PreparationTicketSummary = {
  id: string
  branchId: string
  orderId: string
  orderNumber: string
  serviceChannel: string
  tableReference: string | null
  status: string
  version: number
  itemCount: number
  completedItemCount: number
  acceptedAt: string | null
  startedAt: string | null
  completedAt: string | null
  createdAt: string
  updatedAt: string
}

type PreparationItem = {
  id: string
  productName: string
  variantName: string
  modifiers: unknown
  quantity: number
  note: string | null
  status: string
  startedAt: string | null
  completedAt: string | null
}

type PreparationTicket = Omit<PreparationTicketSummary, "itemCount" | "completedItemCount"> & {
  items: PreparationItem[]
}

type Page<T> = { items: T[]; nextCursor: string | null; hasMore: boolean }

type BranchAvailability = {
  variantId: string
  version: number
  branchId: string
  productName: string
  variantName: string
  available: boolean
  reason: string | null
  expectedRestoredAt: string | null
  changedAt: string | null
}

type PreparationHandoff = {
  id: string
  version: number | null
  branchId: string
  ticketId: string
  orderId: string
  orderNumber: string
  serviceChannel: string
  tableReference: string | null
  status: "preparing" | "awaiting_ready" | "ready" | "handed_over"
  unclaimed: boolean
  readyAt: string | null
  handedOverAt: string | null
  linkageBasis: string | null
  confirmationMethod: string | null
  issueCount: number
  latestIssueReason: string | null
  itemCount: number
  completedItemCount: number
  items: Array<{
    productName: string
    variantName: string
    modifiers: unknown
    quantity: number
    note: string | null
    status: string
  }>
}

type PrintJobStatus = "requested" | "submitted_to_browser" | "operator_confirmed" | "failed" | "unknown" | "fallback_used"

type PrintJob = {
  id: string
  version: number
  branchId: string
  originalPrintJobId: string | null
  sourceKind: "customer_receipt" | "preparation_ticket"
  sourceId: string
  sourceNumber: string
  intendedDestination: string
  document: Record<string, unknown>
  documentFingerprint: string
  reprintReason: string | null
  status: PrintJobStatus
  latestReason: string | null
  requestedAt: string
  submittedAt: string | null
  completedAt: string | null
}

export type {
  BankTransferInstructions,
  BranchAvailability,
  Money,
  OrderOperation,
  OrderSummary,
  Page,
  PaymentActivity,
  PaymentRecovery,
  PaymentRecoveryDecision,
  PaymentRecoveryEvidence,
  PaymentStatus,
  PreparationHandoff,
  PreparationDispatch,
  PreparationItem,
  PreparationTicket,
  PreparationTicketSummary,
  ReconciliationCase,
  ReconciliationCaseRecovery,
  Refund,
  RefundExecutionRecovery,
  RefundRecovery,
  PrintJob,
  PrintJobStatus,
  Settlement,
}
