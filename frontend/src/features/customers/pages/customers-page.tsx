import { useCallback, useEffect, useState } from "react"
import { Clock3, Gift, History, Pencil, Search, ShieldCheck, StickyNote, UserPlus, UsersRound } from "lucide-react"

import { Alert, AlertDescription, AlertTitle } from "@/components/ui/alert"
import { Badge } from "@/components/ui/badge"
import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { Input } from "@/components/ui/input"
import { Label } from "@/components/ui/label"
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from "@/components/ui/select"
import { Table, TableBody, TableCell, TableHead, TableHeader, TableRow } from "@/components/ui/table"
import { useAuth } from "@/features/auth/auth-context"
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

import type { FormEvent } from "react"
import type { CustomerPrivacyCase, CustomerProfile, CustomerPurchase, CustomerSummary } from "@/features/customers/types/customer"

function CustomersPage() {
  const { branch, loading: branchLoading, error: branchError } = useBranchScope()
  const { commandReady } = useAuth()
  const { busySlot, commandError, runCommand, unknownOutcome } = useCommandIntent()
  const [query, setQuery] = useState("")
  const [results, setResults] = useState<CustomerSummary[]>([])
  const [selectedId, setSelectedId] = useState<string | null>(null)
  const [profile, setProfile] = useState<CustomerProfile | null>(null)
  const [history, setHistory] = useState<CustomerPurchase[]>([])
  const [readError, setReadError] = useState<unknown>(null)
  const [message, setMessage] = useState<string | null>(null)
  const [purpose, setPurpose] = useState("marketing_email")
  const [decision, setDecision] = useState<"granted" | "withdrawn">("withdrawn")
  const [requestType, setRequestType] = useState("access")
  const branchId = branch?.id

  const loadProfile = useCallback(async (customerId: string, signal?: AbortSignal) => {
    if (!branchId) return
    const [nextProfile, nextHistory] = await Promise.all([
      readCustomer(branchId, customerId, signal),
      readCustomerHistory(branchId, customerId, signal),
    ])
    setProfile(nextProfile)
    setHistory(nextHistory)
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
    if (!branchId || !query.trim()) return
    setReadError(null)
    try {
      const found = await searchCustomers(branchId, query.trim())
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
    void runCommand("customer:register", JSON.stringify(input), (idempotencyKey) =>
      registerCustomer(branchId, input, { idempotencyKey }),
    ).then((customer) => {
      setResults([customer]); setSelectedId(customer.id); setMessage("Customer Profile đã được tạo đúng một lần.")
      event.currentTarget.reset()
    }).catch(() => undefined)
  }

  function saveConsent() {
    if (!branchId || !profile) return
    const input = { purposeCode: purpose, decision, noticeVersion: "stage-e-v1", collectionContext: "customer-profile" }
    void runCommand("customer:consent", `${profile.id}:${JSON.stringify(input)}`, (idempotencyKey) =>
      recordCustomerConsent(branchId, profile.id, input, { idempotencyKey }),
    ).then(async () => {
      setMessage("Quyết định consent mới đã được nối vào timeline; bằng chứng cũ được giữ nguyên.")
      await loadProfile(profile.id)
    }).catch(() => undefined)
  }

  function openPrivacyCase() {
    if (!branchId || !profile) return
    void runCommand("customer:privacy-case", `${profile.id}:${requestType}`, (idempotencyKey) =>
      openCustomerPrivacyCase(branchId, profile.id, requestType, { idempotencyKey }),
    ).then(async (privacyCase) => {
      setMessage(`Đã mở case ${privacyCase.id.slice(0, 8)}; phản hồi đầu tiên hạn ${new Date(privacyCase.initialResponseDueAt).toLocaleString("vi-VN")}.`)
      await loadProfile(profile.id)
    }).catch(() => undefined)
  }

  function correct(input: { displayName: string; phone?: string; email?: string; preferredLanguage: string }) {
    if (!branchId || !profile) return
    void runCommand("customer:correct", `${profile.id}:${profile.version}:${JSON.stringify(input)}`, (idempotencyKey) =>
      correctCustomer(branchId, profile.id, input, { idempotencyKey, version: profile.version }),
    ).then(async () => {
      setMessage("Profile đã được sửa sau action-bound WebAuthn; lịch sử Order không thay đổi.")
      await loadProfile(profile.id)
    }).catch(() => undefined)
  }

  function addNote(note: string) {
    if (!branchId || !profile) return
    void runCommand("customer:note", `${profile.id}:${note}`, (idempotencyKey) =>
      addCustomerServiceNote(branchId, profile.id, note, { idempotencyKey }),
    ).then(() => setMessage("Service note đã được mã hóa và nối append-only.")).catch(() => undefined)
  }

  function decidePrivacyCase(privacyCase: CustomerPrivacyCase, input: {
    decision: "approve" | "reject"; verificationState: "verified" | "failed"; reason: string
  }) {
    if (!branchId || !profile) return
    void runCommand("customer:privacy-decision", `${privacyCase.id}:${privacyCase.version}:${JSON.stringify(input)}`, (idempotencyKey) =>
      decideCustomerPrivacyCase(branchId, profile.id, privacyCase, input, { idempotencyKey }),
    ).then(async () => {
      setMessage("Privacy case đã được quyết định với bằng chứng xác minh và WebAuthn mới.")
      await loadProfile(profile.id)
    }).catch(() => undefined)
  }

  function anonymize(privacyCase: CustomerPrivacyCase, reason: string) {
    if (!branchId || !profile) return
    void runCommand("customer:anonymize", `${profile.id}:${profile.version}:${privacyCase.id}`, (idempotencyKey) =>
      anonymizeCustomer(branchId, profile, privacyCase.id, reason, { idempotencyKey }),
    ).then(async () => {
      setMessage("Profile đã anonymize; financial/audit evidence được giữ nguyên và Loyalty đã frozen.")
      await loadProfile(profile.id)
    }).catch(() => undefined)
  }

  if (branchLoading) return <p role="status">Đang xác minh Branch…</p>
  if (branchError || !branch) return <OperationFeedback error={branchError ?? new Error("Không có Branch được cấp quyền.")} />

  return <div className="space-y-5">
    <header><p className="text-meta font-bold tracking-label text-brand-clay">CUSTOMER · {branch.name}</p><h1 className="mt-1 text-page font-bold tracking-heading">Customer Profile & Loyalty</h1><p className="mt-1 max-w-3xl text-sm text-muted-foreground">Customer khác User/Employee. Số điện thoại chỉ dùng để tìm hồ sơ trong Organization, không phải bằng chứng danh tính.</p></header>
    {!commandReady && <Alert><AlertTitle>Phiên chỉ đọc</AlertTitle><AlertDescription>Đăng nhập lại để tạo Profile hoặc ghi nhận consent.</AlertDescription></Alert>}
    {message && <Alert role="status"><ShieldCheck /><AlertTitle>Đã ghi nhận</AlertTitle><AlertDescription>{message}</AlertDescription></Alert>}
    <OperationFeedback error={readError} />
    <OperationFeedback error={commandError} unknownOutcome={unknownOutcome} />

    <div className="grid gap-5 xl:grid-cols-[minmax(0,1fr)_24rem]">
      <section className="space-y-4">
        <Card><CardHeader><CardTitle className="flex items-center gap-2"><Search className="size-4" />Tìm Customer</CardTitle><CardDescription>Nhập đúng UUID hoặc số di động Việt Nam canonical 10 chữ số. Hệ thống không đoán hoặc sửa số.</CardDescription></CardHeader><CardContent className="flex gap-2"><Label htmlFor="customer-search" className="sr-only">UUID hoặc số điện thoại</Label><Input id="customer-search" className="min-h-target" value={query} onChange={(event) => setQuery(event.target.value)} onKeyDown={(event) => { if (event.key === "Enter") void search() }} placeholder="0901234567" /><Button className="min-h-target" onClick={() => void search()} disabled={!query.trim()}>Tìm</Button></CardContent></Card>
        <Card><CardHeader><CardTitle className="flex items-center gap-2"><UsersRound className="size-4" />Kết quả tối thiểu hóa</CardTitle><CardDescription>Chỉ tên hiển thị, số masked và lifecycle; không lộ contact đầy đủ.</CardDescription></CardHeader><CardContent className="space-y-2">{results.length === 0 ? <p className="text-sm text-muted-foreground">Chưa có kết quả.</p> : results.map((customer) => <button type="button" key={customer.id} className="flex min-h-target w-full items-center justify-between rounded-lg border p-3 text-left focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring" onClick={() => setSelectedId(customer.id)}><span><strong>{customer.displayName}</strong><span className="ml-2 font-mono text-xs text-muted-foreground">{customer.phoneMasked}</span></span><Badge variant={customer.lifecycleStatus === "active" ? "default" : "secondary"}>{customer.lifecycleStatus}</Badge></button>)}</CardContent></Card>
        {profile && <CustomerDetail key={profile.id} profile={profile} history={history} purpose={purpose} setPurpose={setPurpose} decision={decision} setDecision={setDecision} requestType={requestType} setRequestType={setRequestType} disabled={busySlot !== null || !commandReady} onConsent={saveConsent} onPrivacyCase={openPrivacyCase} onCorrect={correct} onAddNote={addNote} onDecidePrivacyCase={decidePrivacyCase} onAnonymize={anonymize} />}
      </section>
      <form className="space-y-4" onSubmit={submitRegistration}><Card><CardHeader><CardTitle className="flex items-center gap-2"><UserPlus className="size-4" />Đăng ký Customer</CardTitle><CardDescription>Một số hiện tại hoặc đã từng dùng không được tự động gán lại.</CardDescription></CardHeader><CardContent className="space-y-3"><Field name="displayName" label="Tên hiển thị" /><Field name="phone" label="Số di động Việt Nam" inputMode="numeric" /><Field name="email" label="Email (tùy chọn)" type="email" required={false} /><Button className="min-h-target w-full" disabled={!commandReady || busySlot !== null} type="submit"><UserPlus />Tạo Profile</Button></CardContent></Card></form>
    </div>
  </div>
}

function CustomerDetail({ profile, history, purpose, setPurpose, decision, setDecision, requestType, setRequestType, disabled, onConsent, onPrivacyCase, onCorrect, onAddNote, onDecidePrivacyCase, onAnonymize }: {
  profile: CustomerProfile; history: CustomerPurchase[]; purpose: string; setPurpose: (value: string) => void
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
  const [preferredLanguage, setPreferredLanguage] = useState(profile.preferredLanguage)

  function submitCorrection(event: FormEvent<HTMLFormElement>) {
    event.preventDefault()
    onCorrect({
      displayName: displayName.trim(), preferredLanguage,
      ...(phone.trim() ? { phone: phone.trim() } : {}),
      ...(email.trim() ? { email: email.trim() } : {}),
    })
  }

  return <div className="space-y-4"><div className="grid gap-3 md:grid-cols-3"><Metric title="Customer" value={profile.displayName} detail={profile.phoneMasked ?? "Không còn contact"} /><Metric title="Điểm khả dụng" value={String(profile.loyalty.pointsBalance)} detail={`${profile.loyalty.movementSequence} movement`} /><Metric title="Retention review" value={new Date(profile.retentionReviewDueAt).toLocaleDateString("vi-VN")} detail={profile.retentionPolicyCode} /></div>
    <div className="grid gap-4 lg:grid-cols-2">
      <Card><CardHeader><CardTitle className="flex items-center gap-2"><Pencil className="size-4" />Controlled correction</CardTitle><CardDescription>Touch ID/passkey mới là bắt buộc. Bỏ trống phone/email để giữ nguyên contact hiện tại.</CardDescription></CardHeader><CardContent><form className="space-y-3" onSubmit={submitCorrection}><Field name="correct-display-name" label="Tên hiển thị" value={displayName} onChange={(event) => setDisplayName(event.target.value)} /><Field name="correct-phone" label="Số điện thoại mới (nếu đổi)" required={false} inputMode="numeric" value={phone} onChange={(event) => setPhone(event.target.value)} /><Field name="correct-email" label="Email mới (nếu đổi)" required={false} type="email" value={email} onChange={(event) => setEmail(event.target.value)} /><Select value={preferredLanguage} onValueChange={setPreferredLanguage}><SelectTrigger aria-label="Ngôn ngữ ưu tiên"><SelectValue /></SelectTrigger><SelectContent><SelectItem value="vi">Tiếng Việt</SelectItem><SelectItem value="en">English</SelectItem></SelectContent></Select><Button type="submit" disabled={disabled || !displayName.trim()}><ShieldCheck />Verify & correct</Button></form></CardContent></Card>
      <Card><CardHeader><CardTitle className="flex items-center gap-2"><StickyNote className="size-4" />Service note</CardTitle><CardDescription>Chỉ ghi thông tin phục vụ cần thiết; note được mã hóa và append-only.</CardDescription></CardHeader><CardContent className="space-y-3"><Label htmlFor="customer-service-note">Nội dung</Label><Input id="customer-service-note" value={note} maxLength={500} onChange={(event) => setNote(event.target.value)} /><Button variant="outline" disabled={disabled || !note.trim()} onClick={() => { onAddNote(note.trim()); setNote("") }}><StickyNote />Ghi note</Button></CardContent></Card>
    </div>
    <Card><CardHeader><CardTitle className="flex items-center gap-2"><Gift className="size-4" />Consent timeline</CardTitle><CardDescription>Không có opt-in mặc định. Grant/withdrawal là sự kiện append-only.</CardDescription></CardHeader><CardContent className="grid gap-3 md:grid-cols-3"><Select value={purpose} onValueChange={setPurpose}><SelectTrigger aria-label="Mục đích consent"><SelectValue /></SelectTrigger><SelectContent><SelectItem value="service_contact">Service contact</SelectItem><SelectItem value="marketing_email">Marketing email</SelectItem><SelectItem value="marketing_sms">Marketing SMS</SelectItem><SelectItem value="marketing_call">Marketing call</SelectItem></SelectContent></Select><Select value={decision} onValueChange={(value) => setDecision(value as "granted" | "withdrawn")}><SelectTrigger aria-label="Quyết định consent"><SelectValue /></SelectTrigger><SelectContent><SelectItem value="withdrawn">Withdrawn</SelectItem><SelectItem value="granted">Granted</SelectItem></SelectContent></Select><Button className="min-h-target" disabled={disabled} onClick={onConsent}>Ghi nhận quyết định</Button><div className="md:col-span-3 flex flex-wrap gap-2">{Object.entries(profile.consent).map(([key, value]) => <Badge key={key} variant="outline">{key}: {value}</Badge>)}</div></CardContent></Card>
    <Card><CardHeader><CardTitle className="flex items-center gap-2"><Clock3 className="size-4" />Yêu cầu quyền dữ liệu</CardTitle><CardDescription>Mở case với SLA; quyết định, xác minh và anonymization đều yêu cầu WebAuthn riêng.</CardDescription></CardHeader><CardContent className="space-y-4"><div className="flex gap-2"><Select value={requestType} onValueChange={setRequestType}><SelectTrigger aria-label="Loại yêu cầu"><SelectValue /></SelectTrigger><SelectContent>{["access", "correction", "restriction", "objection", "withdrawal", "export", "anonymization"].map((value) => <SelectItem key={value} value={value}>{value}</SelectItem>)}</SelectContent></Select><Button variant="outline" className="min-h-target" disabled={disabled} onClick={onPrivacyCase}>Mở case</Button></div><div className="space-y-3">{profile.privacyCases.map((privacyCase) => <PrivacyCaseRow key={privacyCase.id} privacyCase={privacyCase} disabled={disabled} onDecide={onDecidePrivacyCase} onAnonymize={onAnonymize} />)}{profile.privacyCases.length === 0 && <p className="text-sm text-muted-foreground">Chưa có privacy case.</p>}</div></CardContent></Card>
    <Card><CardHeader><CardTitle className="flex items-center gap-2"><History className="size-4" />Purchase history theo scope</CardTitle><CardDescription>Staff/Manager chỉ Branch hiện tại; Owner có Organization scope.</CardDescription></CardHeader><CardContent><Table><TableHeader><TableRow><TableHead>Order</TableHead><TableHead>Trạng thái</TableHead><TableHead className="text-right">Paid</TableHead><TableHead className="text-right">Refund</TableHead></TableRow></TableHeader><TableBody>{history.map((purchase) => <TableRow key={purchase.id}><TableCell>{purchase.orderNumber}</TableCell><TableCell><Badge variant="secondary">{purchase.status}</Badge></TableCell><TableCell className="text-right">{formatVnd(String(purchase.paidAmount))}</TableCell><TableCell className="text-right">{formatVnd(String(purchase.refundedAmount))}</TableCell></TableRow>)}</TableBody></Table>{history.length === 0 && <p className="py-6 text-center text-sm text-muted-foreground">Chưa có Order đã liên kết.</p>}</CardContent></Card>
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
  const pending = privacyCase.status === "received" || privacyCase.status === "verifying"
  const approvedAnonymization = privacyCase.requestType === "anonymization" && privacyCase.status === "approved" && privacyCase.verificationState === "verified"
  return <div className="rounded-lg border p-3"><div className="flex flex-wrap items-center justify-between gap-2"><div><p className="font-medium">{privacyCase.requestType} · {privacyCase.id.slice(0, 8)}</p><p className="text-xs text-muted-foreground">Action due {new Date(privacyCase.actionDueAt).toLocaleString("vi-VN")}</p></div><div className="flex gap-2"><Badge variant="outline">{privacyCase.verificationState}</Badge><Badge>{privacyCase.status}</Badge></div></div>{pending && <div className="mt-3 grid gap-2 md:grid-cols-[10rem_10rem_minmax(0,1fr)_auto]"><Select value={verificationState} onValueChange={(value) => setVerificationState(value as "verified" | "failed")}><SelectTrigger aria-label="Trạng thái xác minh"><SelectValue /></SelectTrigger><SelectContent><SelectItem value="failed">Failed</SelectItem><SelectItem value="verified">Verified</SelectItem></SelectContent></Select><Select value={decision} onValueChange={(value) => setDecision(value as "approve" | "reject")}><SelectTrigger aria-label="Quyết định case"><SelectValue /></SelectTrigger><SelectContent><SelectItem value="reject">Reject</SelectItem><SelectItem value="approve">Approve</SelectItem></SelectContent></Select><Input aria-label="Lý do quyết định" placeholder="Bằng chứng và lý do" maxLength={500} value={reason} onChange={(event) => setReason(event.target.value)} /><Button disabled={disabled || !reason.trim() || (decision === "approve" && verificationState !== "verified")} onClick={() => onDecide(privacyCase, { decision, verificationState, reason: reason.trim() })}>Verify & decide</Button></div>}{approvedAnonymization && <div className="mt-3 flex gap-2"><Input aria-label="Lý do anonymization" placeholder="Lý do thực thi approved case" maxLength={500} value={reason} onChange={(event) => setReason(event.target.value)} /><Button variant="destructive" disabled={disabled || !reason.trim()} onClick={() => onAnonymize(privacyCase, reason.trim())}>Verify & anonymize</Button></div>}</div>
}

function Metric({ title, value, detail }: { title: string; value: string; detail: string }) { return <Card><CardHeader className="pb-2"><CardDescription>{title}</CardDescription><CardTitle>{value}</CardTitle></CardHeader><CardContent className="text-xs text-muted-foreground">{detail}</CardContent></Card> }
function Field({ name, label, required = true, ...props }: { name: string; label: string; required?: boolean } & React.ComponentProps<"input">) { const id = `customer-${name}`; return <div className="space-y-2"><Label htmlFor={id}>{label}</Label><Input id={id} name={name} required={required} {...props} /></div> }

export { CustomersPage }
