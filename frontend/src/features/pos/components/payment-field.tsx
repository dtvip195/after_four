import { Label } from "@/components/ui/label"

import type { ReactNode } from "react"

function PaymentField({ label, id, children }: { label: string; id: string; children: ReactNode }) {
  return <div className="space-y-1.5"><Label htmlFor={id}>{label}</Label>{children}</div>
}

export { PaymentField }
