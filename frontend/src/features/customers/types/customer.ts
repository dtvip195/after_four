type CustomerSummary = {
  id: string
  displayName: string
  phoneMasked: string | null
  phone: string | null
  lifecycleStatus: string
  contactVerificationState: string
  preferredLanguage: string
  version: number
}

type ConsentState = Record<string, string>

type CustomerProfile = CustomerSummary & {
  emailPresent: boolean
  consent: ConsentState
  retentionPolicyCode: string
  retentionReviewDueAt: string
  loyalty: LoyaltySnapshot
  privacyCases: CustomerPrivacyCase[]
}

type CustomerPrivacyCase = {
  id: string
  requestType: string
  status: string
  verificationState: string
  initialResponseDueAt: string
  actionDueAt: string
  completedAt: string | null
  version: number
}

type LoyaltyEntry = {
  id: string
  branchId: string
  sequenceNumber: number
  movementType: string
  pointsDelta: number
  balanceAfter: number
  reason: string
  effectiveAt: string
}

type LoyaltySnapshot = {
  id: string
  customerId: string
  status: string
  pointsBalance: number
  movementSequence: number
  version: number
  entries: LoyaltyEntry[]
}

type CustomerPurchase = {
  id: string
  branchId: string
  orderNumber: string
  status: string
  grossTotalAmount: number
  loyaltyRedemptionAmount: number
  paidAmount: number
  refundedAmount: number
  revenueAmount: number
  currencyCode: string
  createdAt: string
}

type CustomerPurchaseHistory = {
  items: CustomerPurchase[]
  totalRevenueAmount: number
}

export type {
  ConsentState,
  CustomerProfile,
  CustomerPrivacyCase,
  CustomerPurchase,
  CustomerPurchaseHistory,
  CustomerSummary,
  LoyaltyEntry,
  LoyaltySnapshot,
}
