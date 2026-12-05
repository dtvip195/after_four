import { Badge } from "@/components/ui/badge"
import { operationalStatusLabel, statusPresentation } from "@/features/pos/lib/operational-status"

function OperationalStatusBadge({ status, className = "" }: { status: string; className?: string }) {
  const presentation = statusPresentation[status]
  return (
    <Badge
      variant="outline"
      className={`${presentation?.className ?? "border-border bg-background text-foreground"} ${className}`}
      title={`Trạng thái máy chủ: ${status}`}
    >
      {operationalStatusLabel(status)}
    </Badge>
  )
}

export { OperationalStatusBadge }
