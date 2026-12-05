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
  status: string
  total: Money
  items: OrderItem[]
  confirmedAt: string | null
  paymentExpiresAt: string | null
  createdAt: string
  updatedAt: string
}

type OrderSummary = Omit<OrderOperation, "version" | "items" | "confirmedAt" | "paymentExpiresAt">

type PaymentStatus = {
  id: string
  orderId: string
  fundingStatus: string
  attemptActivity: string
  amounts: { target: Money; successful: Money; refunded: Money }
  fullySettledAt: string | null
  updatedAt: string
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

export type {
  Money,
  OrderOperation,
  OrderSummary,
  Page,
  PaymentActivity,
  PaymentStatus,
  PreparationDispatch,
  PreparationItem,
  PreparationTicket,
  PreparationTicketSummary,
  ReconciliationCase,
  Refund,
  Settlement,
}
