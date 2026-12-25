import { useEffect, useRef } from "react"

import { Alert, AlertDescription } from "@/components/ui/alert"

type FieldErrors<Field extends string> = Partial<Record<Field, string>>

type FormValidationSummaryProps<Field extends string> = {
  errors: FieldErrors<Field>
  fieldIds: Record<Field, string>
}

function FormValidationSummary<Field extends string>({ errors, fieldIds }: FormValidationSummaryProps<Field>) {
  const summaryRef = useRef<HTMLDivElement>(null)
  const entries = Object.entries(errors) as [Field, string | undefined][]
  const errorSignature = entries.map(([field, error]) => `${field}:${error ?? ""}`).join("|")
  useEffect(() => { if (errorSignature) summaryRef.current?.focus() }, [errorSignature])
  return <Alert ref={summaryRef} tabIndex={-1} variant="destructive" role="alert">
    <AlertDescription>
      <ul className="list-disc space-y-1 pl-5">
        {entries.map(([field, error]) => error && <li key={field}>
          <a className="underline underline-offset-2" href={`#${fieldIds[field]}`}>{error}</a>
        </li>)}
      </ul>
    </AlertDescription>
  </Alert>
}

function FieldErrorMessage({ id, error }: { id: string; error?: string }) {
  return error ? <p id={id} role="alert" className="text-sm text-destructive">{error}</p> : null
}

export { FieldErrorMessage, FormValidationSummary }
export type { FieldErrors }
