import { useCallback, useEffect, useState } from "react"
import { Clock3, Gift, History, Pencil, Search, ShieldCheck, StickyNote, UserPlus, UsersRound } from "lucide-react"
import { message as catalogueMessage, messages } from "@after-four/contracts"

import { Alert, AlertDescription, AlertTitle } from "@/components/ui/alert"
import { Badge } from "@/components/ui/badge"
import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { FieldErrorMessage, FormValidationSummary } from "@/components/ui/form-validation"
import { Input } from "@/components/ui/input"
import { Label } from "@/components/ui/label"
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from "@/components/ui/select"
import { Table, TableBody, TableCell, TableHead, TableHeader, TableRow } from "@/components/ui/table"
import { useBrandOperationalAuth } from "@/features/auth/use-brand-operational-auth"
import {
  addCustomerServiceNote,
  anonymizeCustomer,
  correctCustomer,
  decideCustomerPrivacyCase,
  openCustomerPrivacyCase,
  readCustomer,
  readCustomerHistory,
  recordCustomerConsent,
  registerCustomer,
  searchCustomers,
} from "@/features/customers/customer-api"
import { useBranchScope } from "@/features/pos/branch-scope-context"
import { OperationFeedback } from "@/features/pos/components/operation-feedback"
import { useCommandIntent } from "@/features/pos/hooks/use-command-intent"
import { formatVnd } from "@/features/pos/lib/format-vnd"
import { operationalStatusLabel } from "@/lib/operational-status"
import { useFormValidation } from "@/hooks/use-form-validation"

import type { FormEvent } from "react"
import type { FieldErrors } from "@/components/ui/form-validation"
import type { CustomerPrivacyCase, CustomerProfile, CustomerPurchase, CustomerSummary } from "@/features/customers/types/customer"

type SearchField = "query"
type RegistrationField = "displayName" | "phone" | "email"
const searchFieldIds: Record<SearchField, string> = { query: "customer-search" }
const registrationFieldIds: Record<RegistrationField, string> = { displayName: "customer-displayName", phone: "customer-phone", email: "customer-email" }
const phonePattern = /^0\d{9}$/
const emailPattern = /^[^\s@]+@[^\s@]+\.[^\s@]+$/
const privacyRequestLabels: Readonly<Record<string, string>> = {
  access: "Truy cập dữ liệu", correction: "Chỉnh sửa dữ liệu", restriction: "Hạn chế xử lý",
  objection: "Phản đối xử lý", withdrawal: "Rút đồng thuận", export: "Xuất dữ liệu", anonymization: "Ẩn danh hóa",
}
const consentPurposeLabels: Readonly<Record<string, string>> = {
  service_contact: "Liên hệ phục vụ", marketing_email: "Tiếp thị qua email",
  marketing_sms: "Tiếp thị qua SMS", marketing_call: "Tiếp thị qua điện thoại",
}
const consentDecisionLabels: Readonly<Record<string, string>> = { granted: "Đã đồng ý", withdrawn: "Đã rút lại" }
const verificationLabels: Readonly<Record<string, string>> = { failed: "Không đạt", verified: "Đã xác minh" }
const retentionPolicyLabels: Readonly<Record<string, string>> = {
  standard: "Lưu giữ tiêu chuẩn",
  extended: "Lưu giữ mở rộng",
  restricted: "Lưu giữ hạn chế",
}

function finiteLabel(labels: Readonly<Record<string, string>>, value: string, fallback: string) {
  return labels[value] ?? fallback
}

function CustomersPage({ embedded = false }: { embedded?: boolean }) {
  const { branch, loading: branchLoading, error: branchError } = useBranchScope()
  const { commandReady } = useBrandOperationalAuth()
  const { busySlot, commandError, runCommand, unknownOutcome } = useCommandIntent()
  const [query, setQuery] = useState("")
  const [results, setResults] = useState<CustomerSummary[]>([])
  const [selectedId, setSelectedId] = useState<string | null>(null)
  const [profile, setProfile] = useState<CustomerProfile | null>(null)
  const [history, setHistory] = useState<CustomerPurchase[]>([])
  const [totalRevenue, setTotalRevenue] = useState(0)
  const [readError, setReadError] = useState<unknown>(null)
  const [message, setMessage] = useState<string | null>(null)
  const [purpose, setPurpose] = useState("marketing_email")
  const [decision, setDecision] = useState<"granted" | "withdrawn">("withdrawn")
  const [requestType, setRequestType] = useState("access")
  const searchValidation = useFormValidation<SearchField>()
  const registrationValidation = useFormValidation<RegistrationField>()
  const branchId = branch?.id

  const loadProfile = useCallback(async (customerId: string, signal?: AbortSignal) => {
    if (!branchId) return
    const [nextProfile, nextHistory] = await Promise.all([
      readCustomer(branchId, customerId, signal),
      readCustomerHistory(branchId, customerId, signal),
    ])
    setProfile(nextProfile)
    setHistory(nextHistory.items)
    setTotalRevenue(nextHistory.totalRevenueAmount)
  }, [branchId])

  // The effect synchronizes the selected Customer with two authoritative read models.
  useEffect(() => {
    const controller = new AbortController()
    // Loading both read models is the external synchronization owned by this effect.
    // oxlint-disable-next-line react/set-state-in-effect
    if (selectedId) void loadProfile(selectedId, controller.signal).catch((caught: unknown) => {
      if (!(caught instanceof DOMException && caught.name === "AbortError")) setReadError(caught)
    })
    return () => controller.abort()
  }, [loadProfile, selectedId])

  async function search() {
    if (!branchId) return
    const normalized = query.trim()
    const errors: FieldErrors<SearchField> = {}
    if (!normalized) errors.query = messages.customers.errors.customer_search_required
    else if (!phonePattern.test(normalized)) errors.query = messages.customers.errors.customer_search_invalid
    if (!searchValidation.applyFieldErrors(errors)) return
    setReadError(null)
    try {
      const found = await searchCustomers(branchId, normalized)
      setResults(found)
      if (found.length === 1) setSelectedId(found[0].id)
    } catch (caught: unknown) { setReadError(caught) }
  }

  function submitRegistration(event: FormEvent<HTMLFormElement>) {
    event.preventDefault()
    if (!branchId) return
    const form = new FormData(event.currentTarget)
    const input = {
      displayName: String(form.get("displayName") ?? "").trim(),
      phone: String(form.get("phone") ?? "").trim(),
      email: String(form.get("email") ?? "").trim() || undefined,
    }
    const errors: FieldErrors<RegistrationField> = {}
    if (!input.displayName) errors.displayName = messages.customers.errors.customer_name_required
    else if (input.displayName.length > 120) errors.displayName = messages.customers.errors.customer_name_invalid
    if (!input.phone) errors.phone = messages.customers.errors.customer_phone_required
    else if (!phonePattern.test(input.phone)) errors.phone = messages.customers.errors.customer_phone_invalid
    if (input.email && !emailPattern.test(input.email)) errors.email = messages.customers.errors.customer_email_invalid
    if (!registrationValidation.applyFieldErrors(errors)) return
    void runCommand("customer:register", JSON.stringify(input), (idempotencyKey) =>
      registerCustomer(branchId, input, { idempotencyKey }),
    ).then((customer) => {
      setResults([customer]); setSelectedId(customer.id); setMessage(messages.customers.success.profile_created)
      event.currentTarget.reset()
    }).catch(() => undefined)
  }

  function saveConsent() {
    if (!branchId || !profile) return
    const input = { purposeCode: purpose, decision, noticeVersion: "stage-e-v1", collectionContext: "customer-profile" }
    void runCommand("customer:consent", `${profile.id}:${JSON.stringify(input)}`, (idempotencyKey) =>
      recordCustomerConsent(branchId, profile.id, input, { idempotencyKey }),
    ).then(async () => {
      setMessage(messages.customers.success.consent_recorded)
      await loadProfile(profile.id)
    }).catch(() => undefined)
  }

  function openPrivacyCase() {
    if (!branchId || !profile) return
    void runCommand("customer:privacy-case", `${profile.id}:${requestType}`, (idempotencyKey) =>
      openCustomerPrivacyCase(branchId, profile.id, requestType, { idempotencyKey }),
    ).then(async (privacyCase) => {
      setMessage(catalogueMessage("customers.success.privacy_case_opened", { case_id: "hồ sơ hiện tại", due_at: new Date(privacyCase.initialResponseDueAt).toLocaleString("vi-VN") }))
      await loadProfile(profile.id)
    }).catch(() => undefined)
  }

  function correct(input: { displayName: string; phone?: string; email?: string; preferredLanguage: string }) {
    if (!branchId || !profile) return
    void runCommand("customer:correct", `${profile.id}:${profile.version}:${JSON.stringify(input)}`, (idempotencyKey) =>
      correctCustomer(branchId, profile.id, input, { idempotencyKey, version: profile.version }),
    ).then(async () => {
      setMessage(messages.customers.success.profile_updated)
      await loadProfile(profile.id)
    }).catch(() => undefined)
  }

  function addNote(note: string) {
    if (!branchId || !profile) return
    void runCommand("customer:note", `${profile.id}:${note}`, (idempotencyKey) =>
      addCustomerServiceNote(branchId, profile.id, note, { idempotencyKey }),
    ).then(() => setMessage(messages.customers.success.service_note_saved)).catch(() => undefined)
  }

  function decidePrivacyCase(privacyCase: CustomerPrivacyCase, input: {
    decision: "approve" | "reject"; verificationState: "verified" | "failed"; reason: string
  }) {
    if (!branchId || !profile) return
    void runCommand("customer:privacy-decision", `${privacyCase.id}:${privacyCase.version}:${JSON.stringify(input)}`, (idempotencyKey) =>
      decideCustomerPrivacyCase(branchId, profile.id, privacyCase, input, { idempotencyKey }),
    ).then(async () => {
      setMessage(messages.customers.success.privacy_case_decided)
      await loadProfile(profile.id)
    }).catch(() => undefined)
  }

  function anonymize(privacyCase: CustomerPrivacyCase, reason: string) {
    if (!branchId || !profile) return
    void runCommand("customer:anonymize", `${profile.id}:${profile.version}:${privacyCase.id}`, (idempotencyKey) =>
      anonymizeCustomer(branchId, profile, privacyCase.id, reason, { idempotencyKey }),
    ).then(async () => {
      setMessage(messages.customers.success.profile_anonymized)
      await loadProfile(profile.id)
    }).catch(() => undefined)
  }

  if (branchLoading) return <p role="status">Đang xác minh chi nhánh…</p>
  if (branchError || !branch) return <OperationFeedback error={branchError ?? new Error("Không có chi nhánh được cấp quyền.")} />

  return <div className="space-y-5">
    {!embedded && <header><p className="text-meta font-bold tracking-label text-brand-clay">KHÁCH HÀNG · {branch.name}</p><h1 className="mt-1 text-page font-bold tracking-heading">Hồ sơ khách hàng và thân thiết</h1><p className="mt-1 max-w-3xl text-sm text-muted-foreground">Khách hàng khác người dùng và nhân viên. Số điện thoại chỉ dùng để tìm hồ sơ trong thương hiệu, không phải bằng chứng danh tính.</p></header>}
    {!commandReady && <Alert><AlertTitle>Phiên chỉ đọc</AlertTitle><AlertDescription>Đăng nhập lại để tạo hồ sơ hoặc ghi nhận đồng thuận.</AlertDescription></Alert>}
    {message && <Alert role="status"><ShieldCheck /><AlertTitle>Đã ghi nhận</AlertTitle><AlertDescription>{message}</AlertDescription></Alert>}
    <OperationFeedback error={readError} />
    <OperationFeedback error={commandError} unknownOutcome={unknownOutcome} />

    <div className="grid gap-5 xl:grid-cols-[minmax(0,1fr)_24rem]">
      <section className="space-y-4">
        <Card><CardHeader><CardTitle className="flex items-center gap-2"><Search className="size-4" />Tìm khách hàng</CardTitle><CardDescription>Nhập số di động Việt Nam gồm 10 chữ số.</CardDescription></CardHeader><CardContent className="space-y-2">{Object.keys(searchValidation.fieldErrors).length > 0 && <FormValidationSummary errors={searchValidation.fieldErrors} fieldIds={searchFieldIds} />}<div className="flex gap-2"><Label htmlFor={searchFieldIds.query} className="sr-only">Số điện thoại khách hàng</Label><div className="flex-1"><Input id={searchFieldIds.query} className="min-h-target" value={query} onChange={(event) => { setQuery(event.target.value); searchValidation.clearFieldError("query") }} onKeyDown={(event) => { if (event.key === "Enter") void search() }} placeholder="0901234567" aria-invalid={Boolean(searchValidation.fieldErrors.query)} aria-describedby={searchValidation.fieldErrors.query ? `${searchFieldIds.query}-error` : undefined} /><FieldErrorMessage id={`${searchFieldIds.query}-error`} error={searchValidation.fieldErrors.query} /></div><Button className="min-h-target" onClick={() => void search()}>Tìm</Button></div></CardContent></Card>
        <Card><CardHeader><CardTitle className="flex items-center gap-2"><UsersRound className="size-4" />Kết quả tìm kiếm</CardTitle><CardDescription>Hiển thị khách hàng trong phạm vi được phép.</CardDescription></CardHeader><CardContent className="space-y-2">{results.length === 0 ? <p className="text-sm text-muted-foreground">Chưa có kết quả.</p> : results.map((customer) => <button type="button" key={customer.id} className="flex min-h-target w-full items-center justify-between rounded-lg border p-3 text-left focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring" onClick={() => setSelectedId(customer.id)}><span><strong>{customer.displayName}</strong><span className="ml-2 font-mono text-xs text-muted-foreground">{customer.phone ?? customer.phoneMasked}</span></span><Badge variant={customer.lifecycleStatus === "active" ? "default" : "secondary"}>{operationalStatusLabel(customer.lifecycleStatus)}</Badge></button>)}</CardContent></Card>
        {profile && <CustomerDetail key={profile.id} profile={profile} history={history} totalRevenue={totalRevenue} purpose={purpose} setPurpose={setPurpose} decision={decision} setDecision={setDecision} requestType={requestType} setRequestType={setRequestType} disabled={busySlot !== null || !commandReady} onConsent={saveConsent} onPrivacyCase={openPrivacyCase} onCorrect={correct} onAddNote={addNote} onDecidePrivacyCase={decidePrivacyCase} onAnonymize={anonymize} />}
      </section>
      <form className="space-y-4" noValidate onSubmit={submitRegistration}><Card><CardHeader><CardTitle className="flex items-center gap-2"><UserPlus className="size-4" />Đăng ký khách hàng</CardTitle><CardDescription>Một số hiện tại hoặc đã từng dùng không được tự động gán lại.</CardDescription></CardHeader><CardContent className="space-y-3">{Object.keys(registrationValidation.fieldErrors).length > 0 && <FormValidationSummary errors={registrationValidation.fieldErrors} fieldIds={registrationFieldIds} />}<Field name="displayName" label="Tên hiển thị" error={registrationValidation.fieldErrors.displayName} onChange={() => registrationValidation.clearFieldError("displayName")} /><Field name="phone" label="Số di động Việt Nam" inputMode="numeric" error={registrationValidation.fieldErrors.phone} onChange={() => registrationValidation.clearFieldError("phone")} /><Field name="email" label="Email (tùy chọn)" type="email" required={false} error={registrationValidation.fieldErrors.email} onChange={() => registrationValidation.clearFieldError("email")} /><Button className="min-h-target w-full" disabled={!commandReady || busySlot !== null} type="submit"><UserPlus />Tạo hồ sơ</Button></CardContent></Card></form>
    </div>
  </div>
}

function CustomerDetail({ profile, history, totalRevenue, purpose, setPurpose, decision, setDecision, requestType, setRequestType, disabled, onConsent, onPrivacyCase, onCorrect, onAddNote, onDecidePrivacyCase, onAnonymize }: {
  profile: CustomerProfile; history: CustomerPurchase[]; totalRevenue: number; purpose: string; setPurpose: (value: string) => void
  decision: "granted" | "withdrawn"; setDecision: (value: "granted" | "withdrawn") => void
  requestType: string; setRequestType: (value: string) => void; disabled: boolean
  onConsent: () => void; onPrivacyCase: () => void
  onCorrect: (input: { displayName: string; phone?: string; email?: string; preferredLanguage: string }) => void
  onAddNote: (note: string) => void
  onDecidePrivacyCase: (privacyCase: CustomerPrivacyCase, input: { decision: "approve" | "reject"; verificationState: "verified" | "failed"; reason: string }) => void
  onAnonymize: (privacyCase: CustomerPrivacyCase, reason: string) => void
}) {
  const [note, setNote] = useState("")
  const [displayName, setDisplayName] = useState(profile.displayName)
  const [phone, setPhone] = useState("")
  const [email, setEmail] = useState("")
  const [preferredLanguage] = useState(profile.preferredLanguage)
  type DetailField = "displayName" | "phone" | "email" | "note"
  const detailFieldIds: Record<DetailField, string> = { displayName: "customer-correct-display-name", phone: "customer-correct-phone", email: "customer-correct-email", note: "customer-service-note" }
  const validation = useFormValidation<DetailField>()

  function submitCorrection(event: FormEvent<HTMLFormElement>) {
    event.preventDefault()
    const normalizedName = displayName.trim()
    const normalizedPhone = phone.trim()
    const normalizedEmail = email.trim()
    const errors: FieldErrors<DetailField> = {}
    if (!normalizedName) errors.displayName = messages.customers.errors.customer_name_required
    else if (normalizedName.length > 120) errors.displayName = messages.customers.errors.customer_name_invalid
    if (normalizedPhone && !phonePattern.test(normalizedPhone)) errors.phone = messages.customers.errors.customer_phone_invalid
    if (normalizedEmail && !emailPattern.test(normalizedEmail)) errors.email = messages.customers.errors.customer_email_invalid
    if (!validation.applyFieldErrors(errors)) return
    onCorrect({
      displayName: normalizedName, preferredLanguage,
      ...(normalizedPhone ? { phone: normalizedPhone } : {}),
      ...(normalizedEmail ? { email: normalizedEmail } : {}),
    })
  }

  function saveNote() {
    const errors: FieldErrors<DetailField> = {}
    if (!note.trim()) errors.note = messages.customers.errors.service_note_required
    if (!validation.applyFieldErrors(errors)) return
    onAddNote(note.trim()); setNote("")
  }

  return <div className="space-y-4"><div className="grid gap-3 md:grid-cols-4"><Metric title="Khách hàng" value={profile.displayName} detail={profile.phone ?? profile.phoneMasked ?? "Không còn thông tin liên hệ"} /><Metric title="Tổng doanh thu" value={formatVnd(String(totalRevenue))} detail="Đơn đã thanh toán trong phạm vi được phép" /><Metric title="Điểm khả dụng" value={String(profile.loyalty.pointsBalance)} detail={`${profile.loyalty.movementSequence} biến động`} /><Metric title="Rà soát lưu giữ" value={new Date(profile.retentionReviewDueAt).toLocaleDateString("vi-VN")} detail={finiteLabel(retentionPolicyLabels, profile.retentionPolicyCode, "Theo chính sách hiện hành")} /></div>
    <div className="grid gap-4 lg:grid-cols-2">
      <Card><CardHeader><CardTitle className="flex items-center gap-2"><Pencil className="size-4" />Chỉnh sửa có kiểm soát</CardTitle><CardDescription>Cần xác minh bằng Touch ID hoặc Passkey mới. Bỏ trống số điện thoại và email để giữ nguyên thông tin liên hệ hiện tại.</CardDescription></CardHeader><CardContent><form className="space-y-3" noValidate onSubmit={submitCorrection}>{Object.keys(validation.fieldErrors).some((field) => field !== "note") && <FormValidationSummary errors={validation.fieldErrors} fieldIds={detailFieldIds} />}<Field name="correct-display-name" label="Tên hiển thị" value={displayName} error={validation.fieldErrors.displayName} onChange={(event) => { setDisplayName(event.target.value); validation.clearFieldError("displayName") }} /><Field name="correct-phone" label="Số điện thoại mới (nếu đổi)" required={false} inputMode="numeric" value={phone} error={validation.fieldErrors.phone} onChange={(event) => { setPhone(event.target.value); validation.clearFieldError("phone") }} /><Field name="correct-email" label="Email mới (nếu đổi)" required={false} type="email" value={email} error={validation.fieldErrors.email} onChange={(event) => { setEmail(event.target.value); validation.clearFieldError("email") }} /><p className="text-xs text-muted-foreground">Ngôn ngữ ưu tiên hiện tại được giữ nguyên.</p><Button type="submit" disabled={disabled}><ShieldCheck />Xác minh và chỉnh sửa</Button></form></CardContent></Card>
      <Card><CardHeader><CardTitle className="flex items-center gap-2"><StickyNote className="size-4" />Ghi chú phục vụ</CardTitle><CardDescription>Chỉ ghi thông tin phục vụ cần thiết; ghi chú được mã hóa và chỉ được nối thêm.</CardDescription></CardHeader><CardContent className="space-y-3">{validation.fieldErrors.note && <FormValidationSummary errors={{ note: validation.fieldErrors.note }} fieldIds={detailFieldIds} />}<Label htmlFor={detailFieldIds.note}>Nội dung</Label><Input id={detailFieldIds.note} value={note} maxLength={500} onChange={(event) => { setNote(event.target.value); validation.clearFieldError("note") }} aria-invalid={Boolean(validation.fieldErrors.note)} aria-describedby={validation.fieldErrors.note ? `${detailFieldIds.note}-error` : undefined} /><FieldErrorMessage id={`${detailFieldIds.note}-error`} error={validation.fieldErrors.note} /><Button variant="outline" disabled={disabled} onClick={saveNote}><StickyNote />Lưu ghi chú</Button></CardContent></Card>
    </div>
    <Card><CardHeader><CardTitle className="flex items-center gap-2"><Gift className="size-4" />Lịch sử đồng thuận</CardTitle><CardDescription>Không mặc định đồng ý. Mỗi lần đồng ý hoặc rút lại đều được nối vào lịch sử.</CardDescription></CardHeader><CardContent className="grid gap-3 md:grid-cols-3"><Select value={purpose} onValueChange={setPurpose}><SelectTrigger aria-label="Mục đích đồng thuận"><SelectValue /></SelectTrigger><SelectContent><SelectItem value="service_contact">Liên hệ phục vụ</SelectItem><SelectItem value="marketing_email">Tiếp thị qua email</SelectItem><SelectItem value="marketing_sms">Tiếp thị qua SMS</SelectItem><SelectItem value="marketing_call">Tiếp thị qua điện thoại</SelectItem></SelectContent></Select><Select value={decision} onValueChange={(value) => setDecision(value as "granted" | "withdrawn")}><SelectTrigger aria-label="Quyết định đồng thuận"><SelectValue /></SelectTrigger><SelectContent><SelectItem value="withdrawn">Rút lại</SelectItem><SelectItem value="granted">Đồng ý</SelectItem></SelectContent></Select><Button className="min-h-target" disabled={disabled} onClick={onConsent}>Ghi nhận quyết định</Button><div className="md:col-span-3 flex flex-wrap gap-2">{Object.entries(profile.consent).map(([key, value]) => <Badge key={key} variant="outline">{finiteLabel(consentPurposeLabels, key, "Mục đích không xác định")}: {finiteLabel(consentDecisionLabels, value, "Trạng thái không xác định")}</Badge>)}</div></CardContent></Card>
    <Card><CardHeader><CardTitle className="flex items-center gap-2"><Clock3 className="size-4" />Yêu cầu quyền dữ liệu</CardTitle><CardDescription>Mở hồ sơ theo thời hạn phản hồi; quyết định, xác minh và ẩn danh hóa đều yêu cầu quyền quản lý khách hàng phù hợp.</CardDescription></CardHeader><CardContent className="space-y-4"><div className="flex gap-2"><Select value={requestType} onValueChange={setRequestType}><SelectTrigger aria-label="Loại yêu cầu"><SelectValue /></SelectTrigger><SelectContent>{["access", "correction", "restriction", "objection", "withdrawal", "export", "anonymization"].map((value) => <SelectItem key={value} value={value}>{finiteLabel(privacyRequestLabels, value, "Yêu cầu không xác định")}</SelectItem>)}</SelectContent></Select><Button variant="outline" className="min-h-target" disabled={disabled} onClick={onPrivacyCase}>Mở hồ sơ</Button></div><div className="space-y-3">{profile.privacyCases.map((privacyCase) => <PrivacyCaseRow key={privacyCase.id} privacyCase={privacyCase} disabled={disabled} onDecide={onDecidePrivacyCase} onAnonymize={onAnonymize} />)}{profile.privacyCases.length === 0 && <p className="text-sm text-muted-foreground">Chưa có hồ sơ quyền dữ liệu.</p>}</div></CardContent></Card>
    <Card><CardHeader><CardTitle className="flex items-center gap-2"><History className="size-4" />Lịch sử mua hàng theo phạm vi</CardTitle><CardDescription>Nhân sự chỉ đọc lịch sử trong chi nhánh hiện tại theo Hồ sơ quyền.</CardDescription></CardHeader><CardContent><Table><TableHeader><TableRow><TableHead>Đơn hàng</TableHead><TableHead>Trạng thái</TableHead><TableHead className="text-right">Đã thanh toán</TableHead><TableHead className="text-right">Đã hoàn</TableHead></TableRow></TableHeader><TableBody>{history.map((purchase) => <TableRow key={purchase.id}><TableCell>{purchase.orderNumber}</TableCell><TableCell><Badge variant="secondary">{operationalStatusLabel(purchase.status)}</Badge></TableCell><TableCell className="text-right">{formatVnd(String(purchase.paidAmount))}</TableCell><TableCell className="text-right">{formatVnd(String(purchase.refundedAmount))}</TableCell></TableRow>)}</TableBody></Table>{history.length === 0 && <p className="py-6 text-center text-sm text-muted-foreground">Chưa có đơn hàng đã liên kết.</p>}</CardContent></Card>
  </div>
}

function PrivacyCaseRow({ privacyCase, disabled, onDecide, onAnonymize }: {
  privacyCase: CustomerPrivacyCase; disabled: boolean
  onDecide: (privacyCase: CustomerPrivacyCase, input: { decision: "approve" | "reject"; verificationState: "verified" | "failed"; reason: string }) => void
  onAnonymize: (privacyCase: CustomerPrivacyCase, reason: string) => void
}) {
  const [decision, setDecision] = useState<"approve" | "reject">("reject")
  const [verificationState, setVerificationState] = useState<"verified" | "failed">("failed")
  const [reason, setReason] = useState("")
  type PrivacyField = "verification" | "reason"
  const privacyFieldIds: Record<PrivacyField, string> = { verification: `privacy-verification-${privacyCase.id}`, reason: `privacy-reason-${privacyCase.id}` }
  const validation = useFormValidation<PrivacyField>()
  const pending = privacyCase.status === "received" || privacyCase.status === "verifying"
  const approvedAnonymization = privacyCase.requestType === "anonymization" && privacyCase.status === "approved" && privacyCase.verificationState === "verified"
  function decideCase() {
    const errors: FieldErrors<PrivacyField> = {}
    if (!reason.trim()) errors.reason = messages.customers.errors.privacy_reason_required
    if (decision === "approve" && verificationState !== "verified") errors.verification = messages.customers.errors.privacy_verification_required
    if (validation.applyFieldErrors(errors)) onDecide(privacyCase, { decision, verificationState, reason: reason.trim() })
  }
  function anonymizeCase() {
    const errors: FieldErrors<PrivacyField> = {}
    if (!reason.trim()) errors.reason = messages.customers.errors.anonymization_reason_required
    if (validation.applyFieldErrors(errors)) onAnonymize(privacyCase, reason.trim())
  }
  return <div className="rounded-lg border p-3"><div className="flex flex-wrap items-center justify-between gap-2"><div><p className="font-medium">{finiteLabel(privacyRequestLabels, privacyCase.requestType, "Yêu cầu không xác định")}</p><p className="text-xs text-muted-foreground">Hạn xử lý {new Date(privacyCase.actionDueAt).toLocaleString("vi-VN")}</p></div><div className="flex gap-2"><Badge variant="outline">{finiteLabel(verificationLabels, privacyCase.verificationState, "Chưa xác định")}</Badge><Badge>{operationalStatusLabel(privacyCase.status)}</Badge></div></div>{Object.keys(validation.fieldErrors).length > 0 && <div className="mt-3"><FormValidationSummary errors={validation.fieldErrors} fieldIds={privacyFieldIds} /></div>}{pending && <div className="mt-3 grid gap-2 md:grid-cols-[10rem_10rem_minmax(0,1fr)_auto]"><div><Select value={verificationState} onValueChange={(value) => { setVerificationState(value as "verified" | "failed"); validation.clearFieldError("verification") }}><SelectTrigger id={privacyFieldIds.verification} aria-label="Trạng thái xác minh" aria-invalid={Boolean(validation.fieldErrors.verification)} aria-describedby={validation.fieldErrors.verification ? `${privacyFieldIds.verification}-error` : undefined}><SelectValue /></SelectTrigger><SelectContent><SelectItem value="failed">Không đạt</SelectItem><SelectItem value="verified">Đã xác minh</SelectItem></SelectContent></Select><FieldErrorMessage id={`${privacyFieldIds.verification}-error`} error={validation.fieldErrors.verification} /></div><Select value={decision} onValueChange={(value) => setDecision(value as "approve" | "reject")}><SelectTrigger aria-label="Quyết định hồ sơ"><SelectValue /></SelectTrigger><SelectContent><SelectItem value="reject">Từ chối</SelectItem><SelectItem value="approve">Phê duyệt</SelectItem></SelectContent></Select><div><Input id={privacyFieldIds.reason} aria-label="Lý do quyết định" placeholder="Bằng chứng và lý do" maxLength={500} value={reason} onChange={(event) => { setReason(event.target.value); validation.clearFieldError("reason") }} aria-invalid={Boolean(validation.fieldErrors.reason)} aria-describedby={validation.fieldErrors.reason ? `${privacyFieldIds.reason}-error` : undefined} /><FieldErrorMessage id={`${privacyFieldIds.reason}-error`} error={validation.fieldErrors.reason} /></div><Button disabled={disabled} onClick={decideCase}>Xác minh và quyết định</Button></div>}{approvedAnonymization && <div className="mt-3 flex gap-2"><div className="flex-1"><Input id={privacyFieldIds.reason} aria-label="Lý do ẩn danh hóa" placeholder="Lý do thực thi hồ sơ đã phê duyệt" maxLength={500} value={reason} onChange={(event) => { setReason(event.target.value); validation.clearFieldError("reason") }} aria-invalid={Boolean(validation.fieldErrors.reason)} aria-describedby={validation.fieldErrors.reason ? `${privacyFieldIds.reason}-error` : undefined} /><FieldErrorMessage id={`${privacyFieldIds.reason}-error`} error={validation.fieldErrors.reason} /></div><Button variant="destructive" disabled={disabled} onClick={anonymizeCase}>Xác minh và ẩn danh hóa</Button></div>}</div>
}

function Metric({ title, value, detail }: { title: string; value: string; detail: string }) { return <Card><CardHeader className="pb-2"><CardDescription>{title}</CardDescription><CardTitle>{value}</CardTitle></CardHeader><CardContent className="text-xs text-muted-foreground">{detail}</CardContent></Card> }
function Field({ name, label, required = true, error, ...props }: { name: string; label: string; required?: boolean; error?: string } & React.ComponentProps<"input">) { const id = `customer-${name}`; const errorId = `${id}-error`; return <div className="space-y-2"><Label htmlFor={id}>{label}</Label><Input id={id} name={name} required={required} aria-invalid={Boolean(error)} aria-describedby={error ? errorId : undefined} {...props} /><FieldErrorMessage id={errorId} error={error} /></div> }

export { CustomersPage }
