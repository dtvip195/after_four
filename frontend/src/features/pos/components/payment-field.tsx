import { Label } from "@/components/ui/label"

import type { ReactNode } from "react"

function PaymentField({ children, description, error, id, label }: {
  children: ReactNode
  description?: string
  error?: string | null
  id: string
  label: string
}) {
  return <div className="space-y-1.5">
    <Label htmlFor={id}>{label}</Label>
    {children}
    {error ? <p id={`${id}-error`} className="text-xs text-destructive">{error}</p> : description ? <p id={`${id}-description`} className="text-xs text-muted-foreground">{description}</p> : null}
  </div>
}

export { PaymentField }
