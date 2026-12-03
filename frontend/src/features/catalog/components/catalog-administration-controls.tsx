import { useId, useMemo, useState } from "react"
import { Archive } from "lucide-react"

import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { Input } from "@/components/ui/input"
import { Label } from "@/components/ui/label"
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from "@/components/ui/select"
import { Textarea } from "@/components/ui/textarea"
import { LifecycleBadge } from "@/features/catalog/components/lifecycle-badge"
import { catalogMutation } from "@/features/catalog/catalog-api"

import type { LifecycleStatus } from "@/features/catalog/types/catalog"
import type { ReactNode } from "react"

type RunMutation = (action: () => Promise<unknown>, message: string) => Promise<void>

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
  return (
    <form className="flex gap-2" onSubmit={(event) => { event.preventDefault(); void onSave(name) }}>
      <Label className="sr-only" htmlFor={id}>Tên hiển thị</Label>
      <Input id={id} value={name} onChange={(event) => setName(event.target.value)} required />
      <Button type="submit" variant="outline" disabled={busy || name === value}>Lưu</Button>
    </form>
  )
}

function LifecycleActions({
  type,
  recordId,
  status,
  version,
  brandId,
  busy,
  runMutation,
}: {
  type: "categories" | "variants" | "modifier-groups" | "modifier-options"
  recordId: string
  status: LifecycleStatus
  version: number
  brandId: string
  busy: boolean
  runMutation: RunMutation
}) {
  const [reason, setReason] = useState("")
  const actions = useMemo(() => {
    if (status === "draft") return ["activate", "archive"] as const
    if (status === "active") return ["deactivate", "archive"] as const
    if (status === "inactive") return ["activate", "archive"] as const
    return ["restore"] as const
  }, [status])
  return (
    <div className="space-y-2">
      <Label htmlFor={`reason-${recordId}`}>Lý do (bắt buộc khi deactivate/archive/restore)</Label>
      <Textarea id={`reason-${recordId}`} value={reason} onChange={(event) => setReason(event.target.value)} rows={2} />
      <div className="flex flex-wrap gap-2">
        {actions.map((action) => {
          const needsReason = action !== "activate"
          return (
            <Button
              key={action}
              type="button"
              size="sm"
              variant="outline"
              disabled={busy || (needsReason && !reason.trim())}
              onClick={() => void runMutation(
                () => catalogMutation(
                  `/api/v1/brands/${brandId}/catalog/${type}/${recordId}/transitions`,
                  "POST",
                  { action, reason: needsReason ? reason : undefined },
                  { version }
                ),
                `Đã áp dụng chuyển trạng thái ${action}.`
              )}
            >
              {action === "archive" && <Archive aria-hidden="true" />}{action}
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
  pattern,
}: {
  name: string
  label: string
  type?: string
  defaultValue?: string
  inputMode?: "numeric"
  pattern?: string
}) {
  const id = useId()
  return (
    <div className="space-y-1.5">
      <Label htmlFor={id}>{label}</Label>
      <Input
        id={id}
        name={name}
        type={type}
        defaultValue={defaultValue}
        inputMode={inputMode}
        pattern={pattern}
        required
      />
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
  return (
    <div className="space-y-1.5">
      <Label htmlFor={id}>{label}</Label>
      <Select value={value} onValueChange={onChange}>
        <SelectTrigger id={id} className="w-full"><SelectValue placeholder={`Chọn ${label}`} /></SelectTrigger>
        <SelectContent>
          {options.map((option) => <SelectItem key={option.value} value={option.value}>{option.label}</SelectItem>)}
        </SelectContent>
      </Select>
    </div>
  )
}

export { EditNameForm, EntityCard, LifecycleActions, SelectField, TextField }
export type { RunMutation }
