import { useCallback, useEffect, useState } from "react"
import { View } from "react-native"

import { messages, type PrintJob } from "@after-four/contracts"

import { AppText } from "@/components/ui/app-text"
import { Button } from "@/components/ui/button"
import { Card } from "@/components/ui/card"
import { EmptyState, ErrorState, LoadingState } from "@/components/ui/async-state"
import { FormField } from "@/components/ui/form-field"
import { Screen } from "@/components/ui/screen"
import { StatusBadge, StatusBanner } from "@/components/ui/status"
import { useBranch } from "@/features/branch/branch-context"
import { isCanonicalUuid } from "@/features/command-recovery/application/command-operation"
import { createPrintJob, readPrintJobs, recordPrintEvent } from "@/features/operations/frontline-api"
import { SystemPrintAdapter } from "@/features/printing/printer-adapter"
import { useCommandExecutor } from "@/hooks/use-command-executor"
import { spacing } from "@/theme/tokens"

const printer = new SystemPrintAdapter()
const interruptedPrintReason = messages.files.errors.interrupted_print_outcome_unknown
const sourceKindLabels: Readonly<Record<string, string>> = {
  customer_receipt: "Biên nhận khách hàng",
  preparation_ticket: "Phiếu pha chế",
}
const destinationLabels: Readonly<Record<string, string>> = {
  receipt_counter: "Quầy nhận biên nhận",
  preparation_station: "Khu vực pha chế",
  kitchen: "Bếp",
}
const printStatusLabels: Readonly<Record<string, string>> = {
  requested: "Đã yêu cầu",
  submitted_to_browser: "Đã gửi đến hộp thoại hệ thống",
  operator_confirmed: "Nhân viên đã xác nhận",
  failed: "In thất bại",
  unknown: "Kết quả chưa xác định",
  fallback_used: "Đã dùng phương án dự phòng",
}

function PrintJobsScreen() {
  const { branch, hasCapability } = useBranch()
  const [jobs, setJobs] = useState<PrintJob[]>([])
  const [sourceKind, setSourceKind] = useState<PrintJob["sourceKind"]>("customer_receipt")
  const [sourceId, setSourceId] = useState("")
  const [loading, setLoading] = useState(true)
  const [busy, setBusy] = useState<string | null>(null)
  const [error, setError] = useState<string | null>(null)
  const [sourceIdError, setSourceIdError] = useState<string | null>(null)
  const executeCommand = useCommandExecutor()

  const load = useCallback(async () => {
    if (!branch) return
    setLoading(true)
    setError(null)
    try { setJobs(await readPrintJobs(branch.id)) }
    catch (caught: unknown) { setError(caught instanceof Error ? caught.message : messages.files.errors.print_jobs_load_failed) }
    finally { setLoading(false) }
  }, [branch])

  useEffect(() => { queueMicrotask(() => { void load() }) }, [load])

  const create = async () => {
    if (!branch) return
    if (!sourceId.trim()) {
      setSourceIdError(messages.validation.errors.required)
      return
    }
    if (!isCanonicalUuid(sourceId.trim())) {
      setSourceIdError(messages.files.errors.source_uuid_invalid)
      return
    }
    setBusy("create-print")
    setError(null)
    try {
      const payload = { sourceKind, sourceId: sourceId.trim() }
      const job = await executeCommand({
        interaction: "print-job:create",
        operation: "print_job.create",
        target: { kind: "print_source", sourceKind, sourceId: sourceId.trim() },
        payload,
        dispatch: (command) => createPrintJob(branch.id, payload, command),
      })
      setJobs((current) => [job, ...current.filter((item) => item.id !== job.id)])
      setSourceId("")
    } catch (caught: unknown) {
      setError(caught instanceof Error ? caught.message : messages.files.errors.print_job_creation_failed)
    } finally { setBusy(null) }
  }

  const print = async (job: PrintJob) => {
    if (!branch) return
    const slot = `print:${job.id}`
    setBusy(slot)
    setError(null)
    try {
      const submitted = await executeCommand({
        interaction: `${slot}:submit`,
        operation: "print_job.submit_to_system_dialog",
        target: { kind: "print_job", printJobId: job.id },
        payload: { printJobId: job.id, version: job.version, documentFingerprint: job.documentFingerprint },
        dispatch: (command) => recordPrintEvent(branch.id, job, "submitted_to_browser", null, command),
      })
      setJobs((current) => current.map((item) => item.id === submitted.id ? submitted : item))

      const result = await printer.print(submitted)
      const status = result.outcome === "failed" ? "failed" : "unknown"
      const completed = await executeCommand({
        interaction: `${slot}:${status}`,
        operation: status === "failed" ? "print_job.failed" : "print_job.unknown",
        target: { kind: "print_job", printJobId: submitted.id },
        payload: { printJobId: submitted.id, version: submitted.version, status, reason: result.reason },
        dispatch: (command) => recordPrintEvent(branch.id, submitted, status, result.reason, command),
      })
      setJobs((current) => current.map((item) => item.id === completed.id ? completed : item))
    } catch (caught: unknown) {
      setError(caught instanceof Error ? caught.message : messages.files.errors.print_flow_failed)
    } finally { setBusy(null) }
  }

  const reconcileInterrupted = async (job: PrintJob) => {
    if (!branch || job.status !== "submitted_to_browser") return
    const slot = `reconcile:${job.id}`
    setBusy(slot)
    setError(null)
    try {
      const reconciled = await executeCommand({
        interaction: slot,
        operation: "print_job.interrupted.mark_unknown",
        target: { kind: "print_job", printJobId: job.id },
        payload: { printJobId: job.id, version: job.version, reason: interruptedPrintReason },
        dispatch: (command) => recordPrintEvent(branch.id, job, "unknown", interruptedPrintReason, command),
      })
      setJobs((current) => current.map((item) => item.id === reconciled.id ? reconciled : item))
    } catch (caught: unknown) {
      setError(caught instanceof Error ? caught.message : messages.files.errors.interrupted_print_reconciliation_failed)
    } finally { setBusy(null) }
  }

  const reprint = async (job: PrintJob) => {
    if (!branch) return
    const slot = `reprint:${job.id}`
    setBusy(slot)
    setError(null)
    try {
      const payload = {
        sourceKind: job.sourceKind,
        sourceId: job.sourceId,
        originalPrintJobId: job.id,
        reprintReason: messages.files.errors.previous_print_unconfirmed,
      }
      const next = await executeCommand({
        interaction: slot,
        operation: "print_job.reprint.create",
        target: { kind: "print_source", sourceKind: job.sourceKind, sourceId: job.sourceId, originalPrintJobId: job.id },
        payload: { ...payload, documentFingerprint: job.documentFingerprint },
        dispatch: (command) => createPrintJob(branch.id, payload, command),
      })
      setJobs((current) => [next, ...current])
    } catch (caught: unknown) {
      setError(caught instanceof Error ? caught.message : messages.files.errors.reprint_creation_failed)
    } finally { setBusy(null) }
  }

  return (
    <Screen onRefresh={() => void load()} refreshing={loading} subtitle="Hộp thoại hệ thống chỉ là phương án dự phòng, không phải bằng chứng đã in giấy." title="Lệnh in">
      <StatusBanner tone="warning">
        Chưa có mẫu hoặc giao thức máy in. Hộp thoại in hệ thống luôn ghi kết quả vật lý là chưa xác định; ứng dụng không tự đánh dấu nhân viên đã xác nhận.
      </StatusBanner>
      <Card>
        <AppText variant="section" weight="semibold">Tạo chứng từ từ nguồn máy chủ</AppText>
        <View style={{ flexDirection: "row", gap: spacing.sm }}>
          <Button style={{ flex: 1 }} variant={sourceKind === "customer_receipt" ? "secondary" : "outline"} onPress={() => setSourceKind("customer_receipt")}>Biên nhận</Button>
          <Button style={{ flex: 1 }} variant={sourceKind === "preparation_ticket" ? "secondary" : "outline"} onPress={() => setSourceKind("preparation_ticket")}>Phiếu pha chế</Button>
        </View>
        <FormField error={sourceIdError} label="UUID nguồn" autoCapitalize="none" autoCorrect={false} onChangeText={(value) => { setSourceId(value); setSourceIdError(null) }} value={sourceId} />
        <Button disabled={!hasCapability("pos.print_jobs.execute")} loading={busy === "create-print"} onPress={() => void create()}>Tạo lệnh in</Button>
      </Card>
      {loading && jobs.length === 0 ? <LoadingState /> : null}
      {error ? <StatusBanner tone="error">{error}</StatusBanner> : null}
      {!loading && !error && jobs.length === 0 ? <EmptyState title="Chưa có lệnh in" /> : null}
      <View style={{ gap: spacing.sm }}>
        {jobs.map((job) => (
          <Card key={job.id}>
            <View style={{ flexDirection: "row", justifyContent: "space-between", gap: spacing.sm }}>
              <View style={{ flex: 1 }}>
                <AppText weight="semibold">{job.sourceNumber}</AppText>
                <AppText variant="meta" tone="muted">{sourceKindLabels[job.sourceKind] ?? "Nguồn in chưa xác định"} · {destinationLabels[job.intendedDestination] ?? "Điểm in chưa xác định"}</AppText>
              </View>
              <StatusBadge tone={job.status === "operator_confirmed" ? "success" : job.status === "failed" || job.status === "unknown" ? "warning" : "neutral"}>{printStatusLabels[job.status] ?? "Trạng thái in chưa xác định"}</StatusBadge>
            </View>
            {job.latestReason ? <AppText tone="muted">{job.latestReason}</AppText> : null}
            {job.status === "requested" && hasCapability("pos.print_jobs.execute") ? <Button disabled={busy !== null} onPress={() => void print(job)}>Mở hộp thoại in hệ thống</Button> : null}
            {job.status === "submitted_to_browser" && hasCapability("pos.print_jobs.execute") ? (
              <>
                <StatusBanner tone="warning">Kết quả vật lý chưa xác định. Không in lại trước khi ghi nhận trạng thái chưa xác định.</StatusBanner>
                <Button disabled={busy !== null} variant="outline" onPress={() => void reconcileInterrupted(job)}>Ghi nhận lần in bị gián đoạn</Button>
              </>
            ) : null}
            {(job.status === "failed" || job.status === "unknown") && hasCapability("pos.print_jobs.execute") ? <Button disabled={busy !== null} variant="outline" onPress={() => void reprint(job)}>Tạo lần in lại</Button> : null}
          </Card>
        ))}
      </View>
      {error && jobs.length === 0 ? <ErrorState message={error} onRetry={() => void load()} /> : null}
    </Screen>
  )
}

export { PrintJobsScreen }
