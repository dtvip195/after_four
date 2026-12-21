import { apiRequest } from "@/lib/api-client"
import { array, envelope, integer, record, string } from "@/lib/contract-decoder"

type OperationalAnomaly = {
  kind: string
  label: string
  count: number
  actorName: string
}

type OperationalAnomalies = {
  windowDays: number
  since: string
  cancellations: OperationalAnomaly[]
  reprints: OperationalAnomaly[]
  expiredDrafts: OperationalAnomaly[]
  cashVariances: OperationalAnomaly[]
}

function decodeAnomaly(value: unknown): OperationalAnomaly {
  const item = record(value)
  return {
    kind: string(item.kind),
    label: string(item.label),
    count: integer(item.count),
    actorName: string(item.actor_name),
  }
}

function readOperationalAnomalies(branchId: string, signal?: AbortSignal): Promise<OperationalAnomalies> {
  return apiRequest(`/api/v1/branches/${branchId}/operational-anomalies?window_days=7`, { signal })
    .then((value) => {
      const root = record(envelope(value).data)
      return {
        windowDays: integer(root.window_days),
        since: string(root.since),
        cancellations: array(root.cancellations).map(decodeAnomaly),
        reprints: array(root.reprints).map(decodeAnomaly),
        expiredDrafts: array(root.expired_drafts).map(decodeAnomaly),
        cashVariances: array(root.cash_variances).map(decodeAnomaly),
      }
    })
}

export { readOperationalAnomalies }
export type { OperationalAnomalies, OperationalAnomaly }
