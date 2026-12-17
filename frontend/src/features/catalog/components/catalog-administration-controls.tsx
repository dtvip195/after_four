import { createContext, useContext, useId, useMemo, useState } from "react"
import { Archive } from "lucide-react"
import { messages } from "@after-four/contracts"

import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { FieldErrorMessage, FormValidationSummary } from "@/components/ui/form-validation"
import { Input } from "@/components/ui/input"
import { Label } from "@/components/ui/label"
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from "@/components/ui/select"
import { Textarea } from "@/components/ui/textarea"
import { catalogLifecycleActionLabel } from "@/features/catalog/catalog-labels"
import { LifecycleBadge } from "@/features/catalog/components/lifecycle-badge"
import { useFormValidation } from "@/hooks/use-form-validation"

import type { LifecycleStatus } from "@/features/catalog/types/catalog"
import type { ReactNode } from "react"
import type { FieldErrors } from "@/components/ui/form-validation"

const CatalogValidationContext = createContext<{ clear: (name: string) => void; errors: Record<string, string> }>({ clear: () => undefined, errors: {} })

function CatalogForm({ children, className, onSubmit }: { children: ReactNode; className?: string; onSubmit: (form: FormData) => void }) {
  const [fields, setFields] = useState<Record<string, { id: string; message: string }>>({})
  const errors = Object.fromEntries(Object.entries(fields).map(([name, value]) => [name, value.message]))
  const fieldIds = Object.fromEntries(Object.entries(fields).map(([name, value]) => [name, value.id]))
  function clear(name: string) { setFields((current) => { const next = { ...current }; delete next[name]; return next }) }
  function submit(event: React.FormEvent<HTMLFormElement>) {
    event.preventDefault()
    const next: Record<string, { id: string; message: string }> = {}
    for (const control of Array.from(event.currentTarget.elements)) {
      if (!(control instanceof HTMLInputElement || control instanceof HTMLTextAreaElement || control instanceof HTMLSelectElement) || !control.name) continue
      if (control.required && !control.value.trim()) next[control.name] = { id: control.id || control.name, message: messages.validation.errors.required }
      else if (control instanceof HTMLInputElement && control.pattern && control.value && !new RegExp(`^(?:${control.pattern})$`).test(control.value)) next[control.name] = { id: control.id || control.name, message: messages.validation.errors.invalid }
    }
    setFields(next)
    if (Object.keys(next).length === 0) onSubmit(new FormData(event.currentTarget))
  }
  return <CatalogValidationContext.Provider value={{ clear, errors }}><form className={className} noValidate onSubmit={submit}>{Object.keys(fields).length > 0 && <FormValidationSummary errors={errors} fieldIds={fieldIds} />}{children}</form></CatalogValidationContext.Provider>
}

function EntityCard({
  title,
  code,
  status,
  children,
}: {
  title: string
  code: string
  status: LifecycleStatus
  children: ReactNode
}) {
  return (
    <Card size="sm" role="group" aria-label={`${title} ${code}`}>
      <CardHeader>
        <div className="flex items-start justify-between gap-2">
          <div><CardTitle>{title}</CardTitle><CardDescription className="font-mono">{code}</CardDescription></div>
          <LifecycleBadge status={status} />
        </div>
      </CardHeader>
      <CardContent className="space-y-3">{children}</CardContent>
    </Card>
  )
}

function EditNameForm({
  value,
  busy,
  onSave,
}: {
  value: string
  busy: boolean
  onSave: (name: string) => Promise<void>
}) {
  const id = useId()
  const [name, setName] = useState(value)
  type NameField = "name"
  const fieldIds: Record<NameField, string> = { name: id }
  const validation = useFormValidation<NameField>()
  function save() {
    const errors: FieldErrors<NameField> = {}
    if (!name.trim()) errors.name = messages.validation.errors.required
    if (validation.applyFieldErrors(errors)) void onSave(name.trim())
  }
  return (
    <form className="space-y-2" noValidate onSubmit={(event) => { event.preventDefault(); save() }}>
      {Object.keys(validation.fieldErrors).length > 0 && <FormValidationSummary errors={validation.fieldErrors} fieldIds={fieldIds} />}
      <div className="flex gap-2">
      <Label className="sr-only" htmlFor={id}>Tên hiển thị</Label>
      <div className="flex-1"><Input id={id} value={name} onChange={(event) => { setName(event.target.value); validation.clearFieldError("name") }} required aria-invalid={Boolean(validation.fieldErrors.name)} aria-describedby={validation.fieldErrors.name ? `${id}-error` : undefined} /><FieldErrorMessage id={`${id}-error`} error={validation.fieldErrors.name} /></div>
      <Button type="submit" variant="outline" disabled={busy || name === value}>Lưu</Button>
      </div>
    </form>
  )
}

function LifecycleActions({
  type,
  recordId,
  status,
  version,
  busy,
  onTransition,
}: {
  type: "categories" | "variants" | "modifier-groups" | "modifier-options"
  recordId: string
  status: LifecycleStatus
  version: number
  busy: boolean
  onTransition: (
    type: "categories" | "variants" | "modifier-groups" | "modifier-options",
    recordId: string,
    action: string,
    reason: string | undefined,
    version: number
  ) => Promise<void>
}) {
  const [reason, setReason] = useState("")
  type LifecycleField = "reason"
  const fieldIds: Record<LifecycleField, string> = { reason: `reason-${recordId}` }
  const validation = useFormValidation<LifecycleField>()
  const actions = useMemo(() => {
    if (status === "draft") return ["activate", "archive"] as const
    if (status === "active") return ["deactivate", "archive"] as const
    if (status === "inactive") return ["activate", "archive"] as const
    return ["restore"] as const
  }, [status])
  function transition(action: string) {
    const needsReason = action !== "activate"
    const errors: FieldErrors<LifecycleField> = {}
    if (needsReason && !reason.trim()) errors.reason = messages.common.errors.reason_required
    if (validation.applyFieldErrors(errors)) void onTransition(type, recordId, action, needsReason ? reason.trim() : undefined, version)
  }
  return (
    <div className="space-y-2">
      {Object.keys(validation.fieldErrors).length > 0 && <FormValidationSummary errors={validation.fieldErrors} fieldIds={fieldIds} />}
      <Label htmlFor={fieldIds.reason}>Lý do (bắt buộc khi ngừng hoạt động, lưu trữ hoặc khôi phục)</Label>
      <Textarea id={fieldIds.reason} value={reason} onChange={(event) => { setReason(event.target.value); validation.clearFieldError("reason") }} rows={2} aria-invalid={Boolean(validation.fieldErrors.reason)} aria-describedby={validation.fieldErrors.reason ? `${fieldIds.reason}-error` : undefined} />
      <FieldErrorMessage id={`${fieldIds.reason}-error`} error={validation.fieldErrors.reason} />
      <div className="flex flex-wrap gap-2">
        {actions.map((action) => {
          return (
            <Button
              key={action}
              type="button"
              size="sm"
              variant="outline"
              disabled={busy}
              onClick={() => transition(action)}
            >
              {action === "archive" && <Archive aria-hidden="true" />}
              {catalogLifecycleActionLabel(action)}
            </Button>
          )
        })}
      </div>
    </div>
  )
}

function TextField({
  name,
  label,
  type = "text",
  defaultValue,
  inputMode,
  labelClassName,
  pattern,
}: {
  name: string
  label: string
  type?: string
  defaultValue?: string
  inputMode?: "numeric"
  labelClassName?: string
  pattern?: string
}) {
  const id = useId()
  const validation = useContext(CatalogValidationContext)
  const error = validation.errors[name]
  return (
    <div className="space-y-1.5">
      <Label className={labelClassName} htmlFor={id}>{label}</Label>
      <Input
        id={id}
        name={name}
        type={type}
        defaultValue={defaultValue}
        inputMode={inputMode}
        pattern={pattern}
        required
        onChange={() => validation.clear(name)}
        aria-invalid={Boolean(error)}
        aria-describedby={error ? `${id}-error` : undefined}
      />
      <FieldErrorMessage id={`${id}-error`} error={error} />
    </div>
  )
}

function SelectField({
  label,
  value,
  onChange,
  options,
}: {
  label: string
  value: string
  onChange: (value: string) => void
  options: Array<{ value: string; label: string }>
}) {
  const id = useId()
  const validation = useContext(CatalogValidationContext)
  const error = validation.errors[id]
  return (
    <div className="space-y-1.5">
      <Label htmlFor={id}>{label}</Label>
      <Select name={id} required value={value} onValueChange={(next) => { onChange(next); validation.clear(id) }}>
        <SelectTrigger id={id} className="w-full" aria-invalid={Boolean(error)} aria-describedby={error ? `${id}-error` : undefined}><SelectValue placeholder={`Chọn ${label}`} /></SelectTrigger>
        <SelectContent>
          {options.map((option) => <SelectItem key={option.value} value={option.value}>{option.label}</SelectItem>)}
        </SelectContent>
      </Select>
      <FieldErrorMessage id={`${id}-error`} error={error} />
    </div>
  )
}

export { CatalogForm, EditNameForm, EntityCard, LifecycleActions, SelectField, TextField }
