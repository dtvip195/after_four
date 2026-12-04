import { Badge } from "@/components/ui/badge"

import type { LifecycleStatus } from "@/features/catalog/types/catalog"

const labels: Record<LifecycleStatus, string> = {
  draft: "Draft",
  active: "Active",
  inactive: "Inactive",
  archived: "Archived",
}

function LifecycleBadge({ status }: { status: LifecycleStatus }) {
  return <Badge variant={status === "active" ? "default" : "secondary"}>{labels[status]}</Badge>
}

export { LifecycleBadge }
