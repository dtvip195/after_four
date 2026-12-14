import { useCallback, useEffect, useRef, useState } from "react"
import { View } from "react-native"

import type { PrintJob } from "@after-four/contracts"

import { AppText } from "@/components/ui/app-text"
import { Button } from "@/components/ui/button"
import { Card } from "@/components/ui/card"
import { EmptyState, ErrorState, LoadingState } from "@/components/ui/async-state"
import { FormField } from "@/components/ui/form-field"
import { Screen } from "@/components/ui/screen"
import { StatusBadge, StatusBanner } from "@/components/ui/status"
import { useBranch } from "@/features/branch/branch-context"
import { createPrintJob, readPrintJobs, recordPrintEvent } from "@/features/operations/frontline-api"
import { SystemPrintAdapter } from "@/features/printing/printer-adapter"
import { CommandIntentRegistry } from "@/infrastructure/commands/command-intent"
import { spacing } from "@/theme/tokens"

const printer = new SystemPrintAdapter()

function PrintJobsScreen() {
  const { branch, hasCapability } = useBranch()
  const [jobs, setJobs] = useState<PrintJob[]>([])
  const [sourceKind, setSourceKind] = useState<PrintJob["sourceKind"]>("customer_receipt")
  const [sourceId, setSourceId] = useState("")
  const [loading, setLoading] = useState(true)
  const [busy, setBusy] = useState<string | null>(null)
  const [error, setError] = useState<string | null>(null)
  const intents = useRef(new CommandIntentRegistry())

  const load = useCallback(async () => {
    if (!branch) return
    setLoading(true)
    setError(null)
    try { setJobs(await readPrintJobs(branch.id)) }
    catch (caught: unknown) { setError(caught instanceof Error ? caught.message : "Không thể tải Print Jobs.") }
    finally { setLoading(false) }
  }, [branch])

  useEffect(() => { queueMicrotask(() => { void load() }) }, [load])

  const create = async () => {
    if (!branch || !sourceId.trim()) return
    const slot = "create-print"
    setBusy(slot)
    setError(null)
    try {
      const job = await createPrintJob(branch.id, { sourceKind, sourceId: sourceId.trim() }, intents.current.key(slot, `${sourceKind}:${sourceId.trim()}`))
      intents.current.resolved(slot)
      setJobs((current) => [job, ...current.filter((item) => item.id !== job.id)])
      setSourceId("")
    } catch (caught: unknown) {
      intents.current.failed(slot, caught)
      setError(caught instanceof Error ? caught.message : "Không thể tạo Print Job.")
    } finally { setBusy(null) }
  }

  const print = async (job: PrintJob) => {
    if (!branch) return
    const slot = `print:${job.id}`
    setBusy(slot)
    setError(null)
    try {
      const submitted = await recordPrintEvent(
        branch.id,
        job,
        "submitted_to_browser",
        null,
        intents.current.key(`${slot}:submit`, `${job.id}:${job.version}:submit`),
      )
      intents.current.resolved(`${slot}:submit`)
      setJobs((current) => current.map((item) => item.id === submitted.id ? submitted : item))

      const result = await printer.print(submitted)
      const status = result.outcome === "failed" ? "failed" : "unknown"
      const completed = await recordPrintEvent(
        branch.id,
        submitted,
        status,
        result.reason,
        intents.current.key(`${slot}:result`, `${submitted.id}:${submitted.version}:${status}:${result.reason}`),
      )
      intents.current.resolved(`${slot}:result`)
      setJobs((current) => current.map((item) => item.id === completed.id ? completed : item))
    } catch (caught: unknown) {
      setError(caught instanceof Error ? caught.message : "Không thể hoàn tất luồng in.")
    } finally { setBusy(null) }
  }

  const reprint = async (job: PrintJob) => {
    if (!branch) return
    const slot = `reprint:${job.id}`
    setBusy(slot)
    setError(null)
    try {
      const next = await createPrintJob(branch.id, {
        sourceKind: job.sourceKind,
        sourceId: job.sourceId,
        originalPrintJobId: job.id,
        reprintReason: "Kết quả lần in trước chưa được xác nhận vật lý.",
      }, intents.current.key(slot, `${job.id}:${job.documentFingerprint}:reprint`))
      intents.current.resolved(slot)
      setJobs((current) => [next, ...current])
    } catch (caught: unknown) {
      intents.current.failed(slot, caught)
      setError(caught instanceof Error ? caught.message : "Không thể tạo lần in lại.")
    } finally { setBusy(null) }
  }

  return (
    <Screen onRefresh={() => void load()} refreshing={loading} subtitle="System dialog chỉ là fallback; không phải bằng chứng giấy đã in." title="Print Jobs">
      <StatusBanner tone="warning">
        Chưa có model/protocol máy in. expo-print luôn ghi kết quả physical là unknown; ứng dụng không tự đánh dấu operator_confirmed.
      </StatusBanner>
      <Card>
        <AppText variant="section" weight="semibold">Tạo chứng từ từ nguồn backend</AppText>
        <View style={{ flexDirection: "row", gap: spacing.sm }}>
          <Button style={{ flex: 1 }} variant={sourceKind === "customer_receipt" ? "secondary" : "outline"} onPress={() => setSourceKind("customer_receipt")}>Biên nhận</Button>
          <Button style={{ flex: 1 }} variant={sourceKind === "preparation_ticket" ? "secondary" : "outline"} onPress={() => setSourceKind("preparation_ticket")}>Phiếu pha chế</Button>
        </View>
        <FormField label="Source UUID" autoCapitalize="none" autoCorrect={false} onChangeText={setSourceId} value={sourceId} />
        <Button disabled={!hasCapability("pos.print_jobs.execute") || !sourceId.trim()} loading={busy === "create-print"} onPress={() => void create()}>Tạo Print Job</Button>
      </Card>
      {loading && jobs.length === 0 ? <LoadingState /> : null}
      {error ? <StatusBanner tone="error">{error}</StatusBanner> : null}
      {!loading && !error && jobs.length === 0 ? <EmptyState title="Chưa có Print Job" /> : null}
      <View style={{ gap: spacing.sm }}>
        {jobs.map((job) => (
          <Card key={job.id}>
            <View style={{ flexDirection: "row", justifyContent: "space-between", gap: spacing.sm }}>
              <View style={{ flex: 1 }}>
                <AppText weight="semibold">{job.sourceNumber}</AppText>
                <AppText variant="meta" tone="muted">{job.sourceKind} · {job.intendedDestination}</AppText>
              </View>
              <StatusBadge tone={job.status === "operator_confirmed" ? "success" : job.status === "failed" || job.status === "unknown" ? "warning" : "neutral"}>{job.status}</StatusBadge>
            </View>
            {job.latestReason ? <AppText tone="muted">{job.latestReason}</AppText> : null}
            {job.status === "requested" && hasCapability("pos.print_jobs.execute") ? <Button disabled={busy !== null} onPress={() => void print(job)}>Mở hộp thoại in hệ thống</Button> : null}
            {(job.status === "failed" || job.status === "unknown") && hasCapability("pos.print_jobs.execute") ? <Button disabled={busy !== null} variant="outline" onPress={() => void reprint(job)}>Tạo lần in lại</Button> : null}
          </Card>
        ))}
      </View>
      {error && jobs.length === 0 ? <ErrorState message={error} onRetry={() => void load()} /> : null}
    </Screen>
  )
}

export { PrintJobsScreen }
