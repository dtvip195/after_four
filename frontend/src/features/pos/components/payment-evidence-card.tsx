import { FileCheck2 } from "lucide-react"

import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { Input } from "@/components/ui/input"
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from "@/components/ui/select"
import { PaymentField } from "@/features/pos/components/payment-field"
import { validAmount, validDigest } from "@/features/pos/lib/payment-input"

import type { EvidenceSource } from "@/features/pos/hooks/use-payment-workspace"

type PaymentEvidenceCardProps = {
  amount: string
  busy: boolean
  commandReady: boolean
  evidenceDigest: string
  evidenceSource: EvidenceSource
  externalReference: string
  observedAt: string
  onAmount: (value: string) => void
  onDigest: (value: string) => void
  onExternalReference: (value: string) => void
  onObservedAt: (value: string) => void
  onSource: (value: EvidenceSource) => void
  onSubmit: () => void
}

function PaymentEvidenceCard(props: PaymentEvidenceCardProps) {
  const valid = validAmount(props.amount) && props.externalReference.length > 0 &&
    validDigest(props.evidenceDigest) && props.observedAt.length > 0
  return <Card>
    <CardHeader><CardTitle>Bằng chứng thanh toán</CardTitle><CardDescription>Ghi nhận bằng chứng, không tự coi là tiền đã thu.</CardDescription></CardHeader>
    <CardContent className="space-y-3">
      <PaymentField label="Nguồn" id="evidence-source"><Select value={props.evidenceSource} onValueChange={props.onSource}><SelectTrigger id="evidence-source" className="min-h-target w-full"><SelectValue /></SelectTrigger><SelectContent><SelectItem value="customer-claims">Khách hàng khai báo</SelectItem><SelectItem value="bank-observations">Quan sát ngân hàng</SelectItem></SelectContent></Select></PaymentField>
      <PaymentField label="Số tiền minor units" id="evidence-amount"><Input id="evidence-amount" inputMode="numeric" value={props.amount} onChange={(event) => props.onAmount(event.target.value)} /></PaymentField>
      <PaymentField label="Tham chiếu ngoài" id="external-reference"><Input id="external-reference" value={props.externalReference} onChange={(event) => props.onExternalReference(event.target.value)} /></PaymentField>
      <PaymentField label="Evidence digest (SHA-256 hex)" id="evidence-digest"><Input id="evidence-digest" value={props.evidenceDigest} onChange={(event) => props.onDigest(event.target.value.trim().toLowerCase())} aria-invalid={Boolean(props.evidenceDigest) && !validDigest(props.evidenceDigest)} /></PaymentField>
      <PaymentField label="Thời điểm quan sát" id="observed-at"><Input id="observed-at" type="datetime-local" value={props.observedAt} onChange={(event) => props.onObservedAt(event.target.value)} /></PaymentField>
      <Button className="min-h-target w-full" disabled={!props.commandReady || props.busy || !valid} onClick={props.onSubmit}><FileCheck2 />Ghi nhận bằng chứng</Button>
    </CardContent>
  </Card>
}

export { PaymentEvidenceCard }
