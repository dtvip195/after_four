import { useCallback, useEffect, useState } from "react"
import { AlertTriangle, Check, PackageX, RefreshCw } from "lucide-react"
import { messages } from "@after-four/contracts"

import { Alert, AlertDescription, AlertTitle } from "@/components/ui/alert"
import { Badge } from "@/components/ui/badge"
import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { Input } from "@/components/ui/input"
import { Label } from "@/components/ui/label"
import { Textarea } from "@/components/ui/textarea"
import { FieldErrorMessage, FormValidationSummary } from "@/components/ui/form-validation"
import { useBrandOperationalAuth } from "@/features/auth/use-brand-operational-auth"
import { useBranchScope } from "@/features/pos/branch-scope-context"
import { OperationFeedback } from "@/features/pos/components/operation-feedback"
import { changeBranchAvailability, readBranchAvailability } from "@/features/pos/frontline-api"
import { useCommandIntent } from "@/features/pos/hooks/use-command-intent"
import { useFormValidation } from "@/hooks/use-form-validation"

import type { BranchAvailability } from "@/features/pos/types/operations"
import type { FieldErrors } from "@/components/ui/form-validation"

type AvailabilityField = "reason"
const fieldIds: Record<AvailabilityField, string> = { reason: "stockout-reason" }

function AvailabilityPage() {
  const { branch, effectiveCapabilities, loading: branchLoading, error: branchError } = useBranchScope()
  const { commandReady } = useBrandOperationalAuth()
  const [items, setItems] = useState<BranchAvailability[]>([])
  const [selected, setSelected] = useState<BranchAvailability | null>(null)
  const [reason, setReason] = useState("")
  const [expectedRestoredAt, setExpectedRestoredAt] = useState("")
  const [loading, setLoading] = useState(false)
  const [readError, setReadError] = useState<unknown>(null)
  const { busySlot, commandError, runCommand, unknownOutcome } = useCommandIntent()
  const { applyFieldErrors, clearFieldError, fieldErrors } = useFormValidation<AvailabilityField>()
  const branchId = branch?.id
  const canManageAvailability = effectiveCapabilities.includes("pos.catalog.availability.manage")

  const reload = useCallback(async (signal?: AbortSignal) => {
    if (!branchId) return
    setLoading(true)
    setReadError(null)
    try {
      const next = await readBranchAvailability(branchId, signal)
      setItems(next)
      setSelected((current) => current ? next.find((item) => item.variantId === current.variantId) ?? null : null)
    } catch (caught: unknown) {
      if (!(caught instanceof DOMException && caught.name === "AbortError")) setReadError(caught)
    } finally {
      if (!signal?.aborted) setLoading(false)
    }
  }, [branchId])

  useEffect(() => {
    const controller = new AbortController()
    queueMicrotask(() => { void reload(controller.signal) })
    return () => controller.abort()
  }, [reload])

  async function transition(available: boolean) {
    if (!branchId || !selected) return
    const errors: FieldErrors<AvailabilityField> = {}
    if (!available && !reason.trim()) errors.reason = messages.common.errors.reason_required
    if (!applyFieldErrors(errors)) return
    try {
      const next = await runCommand(
        `availability:${selected.variantId}`,
        `${selected.variantId}:${selected.version}:${available}:${reason}:${expectedRestoredAt}`,
        (key) => changeBranchAvailability(branchId, selected, {
          available,
          reason: reason.trim() || null,
          expectedRestoredAt: available || !expectedRestoredAt ? null : new Date(expectedRestoredAt).toISOString(),
        }, { idempotencyKey: key })
      )
      setItems((current) => current.map((item) => item.variantId === next.variantId ? next : item))
      setSelected(next)
      setReason("")
      setExpectedRestoredAt("")
    } catch { /* The shared command hook keeps unknown outcomes recoverable. */ }
  }

  if (branchLoading) return <p role="status">Đang xác minh Chi nhánh…</p>
  if (branchError || !branch) return <OperationFeedback error={branchError ?? new Error("Không có chi nhánh được cấp quyền.")} />

  return <div className="space-y-5">
    <header className="flex flex-col gap-3 sm:flex-row sm:items-end sm:justify-between">
      <div><p className="text-meta font-bold tracking-label text-brand-clay">KHẢ DỤNG · {branch.name}</p><h1 className="mt-1 text-page font-bold tracking-heading">Tạm hết món nhanh</h1><p className="mt-1 text-sm text-muted-foreground">Trạng thái Chi nhánh là nguồn chính thức; không gỡ thực đơn đã công bố và không thay đổi các Đơn hàng đã nhận.</p></div>
      <Button variant="outline" className="min-h-target" disabled={loading} onClick={() => void reload()}><RefreshCw className={loading ? "animate-spin" : ""} />Làm mới</Button>
    </header>
    {!commandReady && <Alert role="status"><AlertTitle>Phiên chỉ đọc</AlertTitle><AlertDescription>Đăng nhập lại để gửi lệnh. Khả năng xem hoặc thay đổi phụ thuộc Hồ sơ Quyền hạn tại Chi nhánh đang chọn.</AlertDescription></Alert>}
    <OperationFeedback error={readError} />
    <OperationFeedback error={commandError} unknownOutcome={unknownOutcome} />
    {loading && <p role="status" className="text-sm text-muted-foreground">Đang tải trạng thái khả dụng chính thức của Chi nhánh…</p>}
    {unknownOutcome && <Alert role="status"><AlertTriangle /><AlertTitle>Kết quả chưa xác định</AlertTitle><AlertDescription>Làm mới danh sách trước khi thử lại; thực đơn và xác nhận từ máy chủ vẫn là nguồn chính thức.</AlertDescription></Alert>}
    <div className="grid gap-5 lg:grid-cols-[minmax(0,1fr)_24rem]">
      <section className="grid gap-3 sm:grid-cols-2 xl:grid-cols-3" aria-label="Trạng thái món theo Chi nhánh">
        {items.length === 0 && !loading ? <Card className="sm:col-span-2"><CardContent className="py-10 text-center text-muted-foreground">Không có món trong Chi nhánh assortment.</CardContent></Card> : items.map((item) => <button key={item.variantId} type="button" className="rounded-xl text-left outline-none focus-visible:ring-2 focus-visible:ring-ring" onClick={() => { setSelected(item); setReason(""); setExpectedRestoredAt(""); applyFieldErrors({}) }}>
          <Card className={selected?.variantId === item.variantId ? "h-full ring-2 ring-primary" : "h-full hover:bg-accent/40"}><CardHeader><div className="flex items-start justify-between gap-2"><div><CardTitle>{item.productName}</CardTitle><CardDescription>{item.variantName} · phiên bản {item.version}</CardDescription></div><Badge variant={item.available ? "default" : "destructive"}>{item.available ? "Đang bán" : "Tạm hết"}</Badge></div></CardHeader><CardContent className="text-sm text-muted-foreground">{item.reason ?? "Chưa có sự kiện tạm hết món"}{item.expectedRestoredAt ? ` · dự kiến ${new Date(item.expectedRestoredAt).toLocaleString("vi-VN")}` : ""}</CardContent></Card>
        </button>)}
      </section>
      <aside aria-label="Thay đổi trạng thái khả dụng">
        {!selected ? <Card><CardContent className="py-10 text-center text-muted-foreground"><PackageX className="mx-auto mb-3 size-8" />Chọn món để xem quyền thao tác.</CardContent></Card> : <Card><CardHeader><CardTitle>{selected.productName}</CardTitle><CardDescription>{selected.variantName} · thay đổi có hiệu lực ngay sau xác nhận backend</CardDescription></CardHeader><CardContent className="space-y-4">
          {!selected.available && <Alert><AlertTitle>Món đang tạm hết</AlertTitle><AlertDescription>Máy bán hàng mới sẽ hiển thị không khả dụng. Đơn hàng đã được chấp nhận không bị thay đổi.</AlertDescription></Alert>}
          {!canManageAvailability ? <Alert><AlertTitle>Chỉ có quyền xem</AlertTitle><AlertDescription>Vai trò hiện tại không được phép thay đổi trạng thái bán tại chi nhánh này.</AlertDescription></Alert> : <>
            {Object.keys(fieldErrors).length > 0 && <FormValidationSummary errors={fieldErrors} fieldIds={fieldIds} />}
            {selected.available && <div className="space-y-2"><Label htmlFor={fieldIds.reason}>Lý do bắt buộc</Label><Textarea id={fieldIds.reason} maxLength={500} value={reason} onChange={(event) => { setReason(event.target.value); clearFieldError("reason") }} placeholder="Ví dụ: hết nguyên liệu trong ca" aria-invalid={Boolean(fieldErrors.reason)} aria-describedby={fieldErrors.reason ? `${fieldIds.reason}-error` : undefined} /><FieldErrorMessage id={`${fieldIds.reason}-error`} error={fieldErrors.reason} /></div>}
            {selected.available && <div className="space-y-2"><Label htmlFor="stockout-expected">Dự kiến bán lại (tùy chọn)</Label><Input id="stockout-expected" type="datetime-local" className="min-h-target" value={expectedRestoredAt} onChange={(event) => setExpectedRestoredAt(event.target.value)} /></div>}
            {selected.available ? <Button variant="destructive" className="min-h-target w-full" disabled={!commandReady || busySlot !== null} onClick={() => void transition(false)}><PackageX />Đánh dấu tạm hết</Button> : <Button className="min-h-target w-full" disabled={!commandReady || busySlot !== null} onClick={() => void transition(true)}><Check />Khôi phục bán</Button>}
            <p className="text-xs text-muted-foreground">Quyền thay đổi được kiểm tra từ Hồ sơ Quyền hạn tại Chi nhánh đang chọn.</p>
          </>}
        </CardContent></Card>}
      </aside>
    </div>
  </div>
}

export { AvailabilityPage }
