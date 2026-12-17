import { FileCheck2 } from "lucide-react"
import { messages } from "@after-four/contracts"

import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { FormValidationSummary } from "@/components/ui/form-validation"
import { Input } from "@/components/ui/input"
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from "@/components/ui/select"
import { PaymentField } from "@/features/pos/components/payment-field"
import { validAmount, validDigest, validEvidenceReference } from "@/features/pos/lib/payment-input"
import { useFormValidation } from "@/hooks/use-form-validation"

import type { EvidenceSource } from "@/features/pos/hooks/use-payment-workspace"
import type { FieldErrors } from "@/components/ui/form-validation"

type EvidenceField = "amount" | "externalReference" | "digest" | "observedAt"
const fieldIds: Record<EvidenceField, string> = { amount: "evidence-amount", externalReference: "external-reference", digest: "evidence-digest", observedAt: "observed-at" }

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
  const { applyFieldErrors, clearFieldError, fieldErrors } = useFormValidation<EvidenceField>()

  function submit() {
    const errors: FieldErrors<EvidenceField> = {}
    if (!props.amount.trim()) errors.amount = messages.payments.errors.evidence_amount_required
    else if (!validAmount(props.amount)) errors.amount = messages.payments.errors.payment_amount_invalid
    if (!props.externalReference.trim()) errors.externalReference = messages.payments.errors.evidence_reference_required
    else if (!validEvidenceReference(props.externalReference)) errors.externalReference = messages.payments.errors.evidence_reference_invalid
    if (!props.evidenceDigest.trim()) errors.digest = messages.payments.errors.evidence_digest_required
    else if (!validDigest(props.evidenceDigest)) errors.digest = messages.payments.errors.evidence_digest_invalid
    if (!props.observedAt) errors.observedAt = messages.payments.errors.evidence_observed_at_required
    else if (Number.isNaN(new Date(props.observedAt).getTime())) errors.observedAt = messages.common.errors.invalid_time
    if (applyFieldErrors(errors)) props.onSubmit()
  }

  return <Card>
    <CardHeader><CardTitle>Bằng chứng thanh toán</CardTitle><CardDescription>Ghi nhận bằng chứng, không tự coi là tiền đã thu.</CardDescription></CardHeader>
    <CardContent className="space-y-3">
      {Object.keys(fieldErrors).length > 0 && <FormValidationSummary errors={fieldErrors} fieldIds={fieldIds} />}
      <PaymentField label="Nguồn" id="evidence-source"><Select value={props.evidenceSource} onValueChange={props.onSource}><SelectTrigger id="evidence-source" className="min-h-target w-full"><SelectValue /></SelectTrigger><SelectContent><SelectItem value="customer-claims">Khách hàng khai báo</SelectItem><SelectItem value="bank-observations">Quan sát ngân hàng</SelectItem></SelectContent></Select></PaymentField>
      <PaymentField label="Số tiền minor units" id={fieldIds.amount} error={fieldErrors.amount}><Input id={fieldIds.amount} className="min-h-target" inputMode="numeric" value={props.amount} onChange={(event) => { props.onAmount(event.target.value); clearFieldError("amount") }} aria-invalid={Boolean(fieldErrors.amount)} aria-describedby={fieldErrors.amount ? `${fieldIds.amount}-error` : undefined} /></PaymentField>
      <PaymentField label="Tham chiếu ngoài" id={fieldIds.externalReference} description="Mã giao dịch hoặc tham chiếu có thể đối chiếu." error={fieldErrors.externalReference}><Input id={fieldIds.externalReference} className="min-h-target" value={props.externalReference} onChange={(event) => { props.onExternalReference(event.target.value); clearFieldError("externalReference") }} aria-invalid={Boolean(fieldErrors.externalReference)} aria-describedby={fieldErrors.externalReference ? `${fieldIds.externalReference}-error` : `${fieldIds.externalReference}-description`} /></PaymentField>
      <PaymentField label="Bản tóm lược bằng chứng (SHA-256 dạng thập lục phân)" id={fieldIds.digest} error={fieldErrors.digest}><Input id={fieldIds.digest} className="min-h-target" value={props.evidenceDigest} onChange={(event) => { props.onDigest(event.target.value.trim().toLowerCase()); clearFieldError("digest") }} aria-invalid={Boolean(fieldErrors.digest)} aria-describedby={fieldErrors.digest ? `${fieldIds.digest}-error` : undefined} /></PaymentField>
      <PaymentField label="Thời điểm quan sát" id={fieldIds.observedAt} error={fieldErrors.observedAt}><Input id={fieldIds.observedAt} className="min-h-target" type="datetime-local" value={props.observedAt} onChange={(event) => { props.onObservedAt(event.target.value); clearFieldError("observedAt") }} aria-invalid={Boolean(fieldErrors.observedAt)} aria-describedby={fieldErrors.observedAt ? `${fieldIds.observedAt}-error` : undefined} /></PaymentField>
      <Button className="min-h-target w-full" disabled={!props.commandReady || props.busy} aria-busy={props.busy} onClick={submit}><FileCheck2 />Ghi nhận bằng chứng</Button>
    </CardContent>
  </Card>
}

export { PaymentEvidenceCard }
