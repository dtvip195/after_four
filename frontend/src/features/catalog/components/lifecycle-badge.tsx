import { Badge } from "@/components/ui/badge"

import type { LifecycleStatus } from "@/features/catalog/types/catalog"

const labels: Record<LifecycleStatus, string> = {
  draft: "Bản nháp",
  active: "Đang hoạt động",
  inactive: "Không hoạt động",
  archived: "Đã lưu trữ",
}

function LifecycleBadge({ status }: { status: LifecycleStatus }) {
  return <Badge variant={status === "active" ? "default" : "secondary"}>{labels[status]}</Badge>
}

export { LifecycleBadge }
