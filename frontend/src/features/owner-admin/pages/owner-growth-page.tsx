import { useCallback, useEffect, useState } from "react"
import { Cable, CheckCircle2, CircleAlert, RefreshCw, ShieldCheck } from "lucide-react"
import { messages } from "@after-four/contracts"

import { Alert, AlertDescription, AlertTitle } from "@/components/ui/alert"
import { Badge } from "@/components/ui/badge"
import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { Input } from "@/components/ui/input"
import { Label } from "@/components/ui/label"
import { Table, TableBody, TableCell, TableHead, TableHeader, TableRow } from "@/components/ui/table"
import { useOwnerAuth } from "@/features/owner-admin/owner-auth-context"
import {
  commandOwnerAdministrationWithStepUp,
  readOwnerBrandBranches,
  readOwnerAdministration,
} from "@/features/owner-admin/owner-api"
import { asRecord } from "@/lib/representation"
import { formatVnd } from "@/features/pos/lib/format-vnd"
import { operationalStatusLabel } from "@/lib/operational-status"
import { OwnerPlatformShell } from "@/features/owner-admin/components/owner-platform-shell"
import { timezoneLabel } from "@/features/owner-admin/lib/owner-dashboard-model"
import { ownerErrorMessage } from "@/features/owner-admin/lib/owner-error"

type Row = Record<string, unknown>
function rows(value: unknown) { return Array.isArray(value) ? value.map(asRecord) : [] }
function text(value: unknown) { return typeof value === "string" || typeof value === "number" ? String(value) : "—" }
function number(value: unknown) { return typeof value === "number" ? value : 0 }

function OwnerGrowthPage() {
  const { commandReady, session } = useOwnerAuth()
  const [branches, setBranches] = useState<Row[]>([])
  const [onboarding, setOnboarding] = useState<Row[]>([])
  const [integrations, setIntegrations] = useState<Row[]>([])
  const [overview, setOverview] = useState<Row>({})
  const [loading, setLoading] = useState(true)
  const [busy, setBusy] = useState<string | null>(null)
  const [error, setError] = useState<string | null>(null)
  const [message, setMessage] = useState<string | null>(null)

  const load = useCallback(async () => {
    setLoading(true); setError(null)
    try {
      const [branchPayload, onboardingPayload, integrationPayload, overviewPayload] = await Promise.all([
        readOwnerBrandBranches(),
        readOwnerAdministration("branch-onboarding"),
        readOwnerAdministration("integrations"),
        readOwnerAdministration("growth-overview"),
      ])
      setBranches(rows(branchPayload.branches))
      setOnboarding(rows(onboardingPayload.onboarding))
      setIntegrations(rows(integrationPayload.integrations))
      setOverview(overviewPayload)
    } catch (caught: unknown) { setError(ownerErrorMessage(caught, messages.brand.errors.growth_control_plane_load_failed)) }
    finally { setLoading(false) }
  }, [])

  // Load the Owner-scoped control plane after authentication establishes the route.
  // oxlint-disable-next-line react/set-state-in-effect
  useEffect(() => { void load() }, [load])

  async function run(slot: string, command: () => Promise<unknown>, success: string) {
    setBusy(slot); setError(null); setMessage(null)
    try { await command(); setMessage(success); await load() }
    catch (caught: unknown) { setError(ownerErrorMessage(caught, messages.common.errors.request_failed)) }
    finally { setBusy(null) }
  }

  const growthRows = rows(overview.branches)
  const totals = asRecord(overview.totals ?? {})

  return <OwnerPlatformShell
    pageTitle="Tăng trưởng và mức độ hoàn thiện nền tảng"
    pageDescription="Theo dõi tiến độ tiếp nhận chi nhánh, tích hợp và các chỉ số được hệ thống cung cấp."
    pageActions={<Button variant="outline" disabled={loading} onClick={() => void load()}><RefreshCw aria-hidden="true" className={loading ? "animate-spin" : undefined} />Làm mới</Button>}
  >
    <div className="space-y-6">
      {error && <Alert variant="destructive"><CircleAlert /><AlertTitle>{messages.common.errors.operation_failed_title}</AlertTitle><AlertDescription>{error}</AlertDescription></Alert>}
      {message && <Alert><CheckCircle2 /><AlertTitle>Đã ghi nhận</AlertTitle><AlertDescription>{message}</AlertDescription></Alert>}
      <div className="grid gap-3 sm:grid-cols-3"><Metric title="Khách hàng đang hoạt động" value={text(totals.active_customers)} /><Metric title="Hồ sơ quyền riêng tư đang mở" value={text(totals.open_privacy_cases)} /><Metric title="Điểm chưa sử dụng" value={text(totals.outstanding_loyalty_points)} /></div>
      <section className="space-y-3"><div><h2 className="text-xl font-semibold">Tiếp nhận chi nhánh</h2><p className="text-sm text-muted-foreground">Chỉ cài đặt vận hành là chưa đủ: phải có phân công quản lý, thực đơn đã xuất bản và phạm vi bán tại chỗ.</p></div>{onboarding.length === 0 ? <Alert><AlertTitle>Không có hồ sơ tiếp nhận mới</AlertTitle><AlertDescription>Các chi nhánh hiện có là trạng thái vận hành cũ; hệ thống không dựng lại danh sách kiểm tra lịch sử. Chi nhánh mới do chủ sở hữu tạo sẽ xuất hiện ở đây.</AlertDescription></Alert> : <div className="grid gap-4 xl:grid-cols-2">{onboarding.map((profile) => <BranchOnboardingCard key={String(profile.id)} brandId={session?.brandId ?? ""} profile={profile} branch={branches.find((branch) => branch.id === profile.branch_id) ?? {}} commandReady={commandReady} busy={busy} run={run} />)}</div>}</section>
      <Card><CardHeader><CardTitle>So sánh hiệu quả chi nhánh</CardTitle><CardDescription>Chỉ dùng dữ kiện vận hành chính thức; không tự đặt mục tiêu hoặc tuyên bố chuẩn so sánh.</CardDescription></CardHeader><CardContent><Table><TableHeader><TableRow><TableHead>Chi nhánh</TableHead><TableHead className="text-right">Khách hàng đã tạo</TableHead><TableHead className="text-right">Đơn hàng</TableHead><TableHead className="text-right">Doanh số gộp</TableHead><TableHead className="text-right">Điểm thân thiết</TableHead><TableHead className="text-right">Đã thanh toán</TableHead><TableHead className="text-right">Đã hoàn</TableHead></TableRow></TableHeader><TableBody>{growthRows.map((row) => { const branch = asRecord(row.branch); return <TableRow key={String(branch.id)}><TableCell><span className="font-medium">{text(branch.name)}</span><Badge variant="outline" className="ml-2">{operationalStatusLabel(text(branch.status))}</Badge></TableCell><TableCell className="text-right">{text(row.customer_profiles_created)}</TableCell><TableCell className="text-right">{text(row.orders)}</TableCell><TableCell className="text-right">{formatVnd(String(number(row.gross_sales_vnd)))}</TableCell><TableCell className="text-right">{formatVnd(String(number(row.loyalty_redemption_vnd)))}</TableCell><TableCell className="text-right">{formatVnd(String(number(row.successful_payment_vnd)))}</TableCell><TableCell className="text-right">{formatVnd(String(number(row.refunded_vnd)))}</TableCell></TableRow> })}</TableBody></Table>{growthRows.length === 0 && <p className="py-6 text-center text-sm text-muted-foreground">Thương hiệu chưa có chi nhánh.</p>}</CardContent></Card>
      <section className="space-y-3"><div><h2 className="text-xl font-semibold">Tích hợp đã định danh</h2><p className="text-sm text-muted-foreground">Chỉ email Resend đã có bộ chuyển đổi, webhook, cơ chế thử lại và sổ giao nhận. Chức năng chưa chọn nhà cung cấp cụ thể vẫn bị khóa.</p></div><div className="grid gap-4 lg:grid-cols-2">{integrations.map((integration) => <IntegrationCard key={String(integration.code)} integration={integration} />)}</div></section>
    </div>
  </OwnerPlatformShell>
}

function BranchOnboardingCard({ brandId, profile, branch, commandReady, busy, run }: {
  brandId: string; profile: Row; branch: Row; commandReady: boolean; busy: string | null
  run: (slot: string, command: () => Promise<unknown>, success: string) => Promise<void>
}) {
  const current = asRecord(profile.operational_settings ?? {})
  const prerequisites = asRecord(profile.prerequisites ?? {})
  const [serviceMode, setServiceMode] = useState(typeof current.service_mode === "string" ? current.service_mode : "counter_service")
  const [openingTime, setOpeningTime] = useState(typeof current.opening_time === "string" ? current.opening_time : "07:00")
  const [closingTime, setClosingTime] = useState(typeof current.closing_time === "string" ? current.closing_time : "22:00")
  const id = String(profile.branch_id)
  const version = number(profile.version)
  const settings = { service_mode: serviceMode, opening_time: openingTime, closing_time: closingTime }
  const configureInput = { brand_id: brandId, id, settings, expected_version: version }
  const transitionInput = { brand_id: brandId, id, expected_version: version }
  const ready = profile.ready === true
  return (
    <Card>
      <CardHeader>
        <div className="flex items-start justify-between gap-3">
          <div>
            <CardTitle>{text(branch.name)}</CardTitle>
            <CardDescription>{timezoneLabel(text(branch.timezone_name))} · Chi nhánh {operationalStatusLabel(text(branch.status))}</CardDescription>
          </div>
          <Badge variant={profile.onboarding_status === "active" ? "default" : "secondary"}>{operationalStatusLabel(text(profile.onboarding_status))}</Badge>
        </div>
      </CardHeader>
      <CardContent className="space-y-4">
        <div className="grid gap-2 sm:grid-cols-2">
          {Object.entries(prerequisites).map(([key, value]) => (
            <div key={key} className="flex items-center gap-2 text-sm">
              {value === true ? <CheckCircle2 className="size-4 text-emerald-600" /> : <CircleAlert className="size-4 text-amber-600" />}
              <span>{prerequisiteLabel(key)}</span>
            </div>
          ))}
        </div>
        <div className="grid gap-3 sm:grid-cols-3">
          <Field label="Mô hình phục vụ" value={serviceMode} onChange={setServiceMode} />
          <Field label="Giờ mở cửa" value={openingTime} onChange={setOpeningTime} type="time" />
          <Field label="Giờ đóng cửa" value={closingTime} onChange={setClosingTime} type="time" />
        </div>
        <div className="flex flex-wrap gap-2">
          <Button variant="outline" disabled={!commandReady || busy !== null} onClick={() => void run(`configure:${id}`, () => commandOwnerAdministrationWithStepUp(`branches/${id}/onboarding`, configureInput, "platform.owner.branch.configure", id, { resource_type: "branch_onboarding", resource_reference: id, approval_decision: "configure", attributes: configureInput }, "PATCH", version), messages.brand.success.branch_settings_verified)}><ShieldCheck />Xác minh và lưu</Button>
          {profile.onboarding_status !== "active" && <Button disabled={!commandReady || busy !== null || !ready} onClick={() => void run(`activate:${id}`, () => commandOwnerAdministrationWithStepUp(`branches/${id}/activation`, transitionInput, "platform.owner.branch.activate", id, { resource_type: "branch_onboarding", resource_reference: id, approval_decision: "activate", attributes: transitionInput }, "POST", version), messages.brand.success.branch_activated)}>Kích hoạt</Button>}
          {profile.onboarding_status === "active" && <Button variant="destructive" disabled={!commandReady || busy !== null} onClick={() => void run(`suspend:${id}`, () => commandOwnerAdministrationWithStepUp(`branches/${id}/suspension`, transitionInput, "platform.owner.branch.suspend", id, { resource_type: "branch_onboarding", resource_reference: id, approval_decision: "suspend", attributes: transitionInput }, "POST", version), messages.brand.success.branch_suspended)}>Tạm ngưng</Button>}
        </div>
      </CardContent>
    </Card>
  )
}

function IntegrationCard({ integration }: { integration: Row }) {
  const configuration = asRecord(integration.configuration ?? {})
  const operations = integration.operations ? asRecord(integration.operations) : null
  return <Card><CardHeader><div className="flex items-start justify-between gap-3"><div><CardTitle className="flex items-center gap-2"><Cable className="size-4" />{integrationLabel(text(integration.code))}</CardTitle><CardDescription>Nhà cung cấp: {providerLabel(text(integration.provider))}</CardDescription></div><Badge variant={integration.status === "enabled" ? "default" : "secondary"}>{operationalStatusLabel(text(integration.status))}</Badge></div></CardHeader><CardContent className="space-y-3">{integration.reason ? <p className="text-sm text-muted-foreground">Chưa đủ điều kiện kích hoạt tích hợp này.</p> : <><div className="grid grid-cols-2 gap-2 text-sm">{Object.entries(configuration).map(([key, value]) => <div key={key} className="rounded-md border p-2"><span className="text-xs text-muted-foreground">{integrationConfigurationLabel(key)}</span><p>{integrationConfigurationValue(key, value)}</p></div>)}</div>{operations && <p className="text-xs text-muted-foreground">Quá hạn {text(operations.overdue_delivery_count)} · thời hạn giữ đã cũ {text(operations.stale_lease_count)} · sự kiện chưa liên kết {text(operations.orphaned_provider_event_count)} · chặn gửi {text(operations.active_suppression_count)}</p>}</>}</CardContent></Card>
}

function Field({ label, value, onChange, type = "text" }: { label: string; value: string; onChange: (value: string) => void; type?: string }) {
  const id = `branch-${label.toLowerCase().replaceAll(" ", "-")}`
  if (label === "Mô hình phục vụ") {
    const modes = [
      { value: "counter_service", label: "Phục vụ tại quầy" },
      { value: "table_service", label: "Phục vụ tại bàn" },
      { value: "self_service", label: "Tự phục vụ" },
    ]
    return <div className="space-y-2"><Label htmlFor={id}>{label}</Label><select id={id} className="h-9 w-full rounded-md border bg-background px-3 text-sm" value={value} onChange={(event) => onChange(event.target.value)}>{!modes.some((mode) => mode.value === value) && <option value={value}>Mô hình hiện tại</option>}{modes.map((mode) => <option key={mode.value} value={mode.value}>{mode.label}</option>)}</select></div>
  }
  return <div className="space-y-2"><Label htmlFor={id}>{label}</Label><Input id={id} type={type} value={value} onChange={(event) => onChange(event.target.value)} /></div>
}
function Metric({ title, value }: { title: string; value: string }) { return <Card><CardHeader className="pb-2"><CardDescription>{title}</CardDescription><CardTitle className="numeric-data text-3xl">{value}</CardTitle></CardHeader></Card> }

function prerequisiteLabel(value: string) {
  const labels: Readonly<Record<string, string>> = {
    operational_settings_configured: "Đã cấu hình vận hành", operational_settings_valid: "Cấu hình vận hành hợp lệ",
    manager_assigned: "Đã phân công quản lý", catalog_published: "Đã xuất bản danh mục", published_menu_present: "Có thực đơn đã xuất bản",
    local_availability_configured: "Đã cấu hình khả dụng tại chỗ", local_assortment_present: "Có phạm vi bán tại chỗ",
  }
  return labels[value] ?? "Điều kiện chưa xác định"
}

function integrationLabel(value: string) {
  return ({ resend_email: "Email giao dịch", customer_marketing_sms: "SMS tiếp thị khách hàng" } as Readonly<Record<string, string>>)[value] ?? "Tích hợp chưa xác định"
}

function providerLabel(value: string) {
  return ({ resend: "Resend", not_selected: "Chưa chọn" } as Readonly<Record<string, string>>)[value] ?? "Chưa xác định"
}

function integrationConfigurationLabel(value: string) {
  const labels: Readonly<Record<string, string>> = {
    delivery_enabled: "Cho phép gửi", api_key_present: "Đã có khóa truy cập", webhook_signing_secret_present: "Đã có bí mật ký webhook",
    sender_address_present: "Đã có địa chỉ gửi", runtime_configuration_valid: "Cấu hình vận hành hợp lệ",
  }
  return labels[value] ?? "Thông tin cấu hình"
}

function integrationConfigurationValue(_key: string, value: unknown) {
  if (value === true) return "Có"
  if (value === false) return "Không"
  if (typeof value === "number") return new Intl.NumberFormat("vi-VN").format(value)
  if (typeof value !== "string") return "Đã cấu hình"
  const labels: Readonly<Record<string, string>> = {
    combined: "Kết hợp",
    current_process: "Tiến trình hiện tại",
    requires_independent_worker_health: "Cần kiểm tra sức khỏe tiến trình độc lập",
    verify_in_resend_control_plane: "Xác minh trong hệ thống điều khiển email",
  }
  return labels[value] ?? "Đã cấu hình"
}

export { OwnerGrowthPage }
