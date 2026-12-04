import { useState } from "react"
import { Plus, Settings2 } from "lucide-react"

import { Button } from "@/components/ui/button"
import { Card, CardContent } from "@/components/ui/card"
import { Checkbox } from "@/components/ui/checkbox"
import {
  EditNameForm,
  EntityCard,
  LifecycleActions,
  SelectField,
  TextField,
} from "@/features/catalog/components/catalog-administration-controls"
import { LifecycleBadge } from "@/features/catalog/components/lifecycle-badge"
import { catalogMutation } from "@/features/catalog/catalog-api"

import type { RunMutation } from "@/features/catalog/components/catalog-administration-controls"
import type { CatalogAdministrationSnapshot } from "@/features/catalog/types/catalog"

function CatalogModifierPanel({
  snapshot,
  brandId,
  busy,
  runMutation,
}: {
  snapshot: CatalogAdministrationSnapshot
  brandId: string
  busy: boolean
  runMutation: RunMutation
}) {
  const [groupId, setGroupId] = useState("")
  const [productId, setProductId] = useState("")
  const [variantId, setVariantId] = useState("all")
  const [applicationEnabled, setApplicationEnabled] = useState(true)
  return (
    <div className="grid gap-5 lg:grid-cols-2">
      <section className="space-y-3" aria-label="Modifier Groups & Options">
        <h2 className="text-section font-semibold">Modifier Groups & Options</h2>
        <Card size="sm"><CardContent>
          <form className="grid gap-3 pt-1 sm:grid-cols-2" onSubmit={(event) => {
            event.preventDefault()
            const form = new FormData(event.currentTarget)
            void runMutation(
              () => catalogMutation(`/api/v1/brands/${brandId}/catalog/modifier-groups`, "POST", {
                code: form.get("code"),
                name: form.get("name"),
                minimum_selections: Number(form.get("minimum")),
                maximum_selections: Number(form.get("maximum")),
              }),
              "Đã tạo Modifier Group ở trạng thái Draft."
            )
          }}>
            <TextField name="code" label="Group code" /><TextField name="name" label="Tên Group" />
            <TextField name="minimum" label="Minimum" type="number" defaultValue="0" />
            <TextField name="maximum" label="Maximum" type="number" defaultValue="1" />
            <Button className="sm:col-span-2" disabled={busy}><Plus aria-hidden="true" />Tạo Group</Button>
          </form>
        </CardContent></Card>
        <Card size="sm"><CardContent>
          <form className="space-y-3 pt-1" onSubmit={(event) => {
            event.preventDefault()
            const form = new FormData(event.currentTarget)
            void runMutation(
              () => catalogMutation(`/api/v1/brands/${brandId}/catalog/modifier-options`, "POST", {
                modifier_group_id: groupId,
                code: form.get("code"),
                name: form.get("name"),
              }),
              "Đã tạo Modifier Option ở trạng thái Draft."
            )
          }}>
            <SelectField
              label="Group"
              value={groupId}
              onChange={setGroupId}
              options={snapshot.modifier_groups.map((item) => ({ value: item.id, label: item.name }))}
            />
            <TextField name="code" label="Option code" /><TextField name="name" label="Tên Option" />
            <Button disabled={busy || !groupId}><Plus aria-hidden="true" />Tạo Option</Button>
          </form>
        </CardContent></Card>
      </section>
      <section className="space-y-3" aria-label="Applicability">
        <h2 className="text-section font-semibold">Applicability</h2>
        <Card size="sm"><CardContent>
          <form className="space-y-3 pt-1" onSubmit={(event) => {
            event.preventDefault()
            const form = new FormData(event.currentTarget)
            void runMutation(
              () => catalogMutation(`/api/v1/brands/${brandId}/catalog/modifier-applications`, "PUT", {
                modifier_group_id: groupId,
                product_id: productId,
                variant_id: variantId === "all" ? null : variantId,
                enabled: applicationEnabled,
                position: Number(form.get("position")),
              }),
              "Đã cập nhật phạm vi Modifier."
            )
          }}>
            <SelectField
              label="Group"
              value={groupId}
              onChange={setGroupId}
              options={snapshot.modifier_groups.map((item) => ({ value: item.id, label: item.name }))}
            />
            <SelectField
              label="Product"
              value={productId}
              onChange={(value) => { setProductId(value); setVariantId("all") }}
              options={snapshot.products.map((item) => ({ value: item.id, label: item.name }))}
            />
            <SelectField
              label="Variant (tùy chọn)"
              value={variantId}
              onChange={setVariantId}
              options={[
                { value: "all", label: "Tất cả Variant của Product" },
                ...snapshot.variants
                  .filter((item) => item.product_id === productId)
                  .map((item) => ({ value: item.id, label: item.name })),
              ]}
            />
            <TextField name="position" label="Thứ tự" type="number" defaultValue="0" />
            <label className="flex min-h-target items-center gap-2 text-sm">
              <Checkbox
                checked={applicationEnabled}
                onCheckedChange={(checked) => setApplicationEnabled(checked === true)}
              />
              Enabled
            </label>
            <Button disabled={busy || !groupId || !productId}><Settings2 aria-hidden="true" />Áp dụng Group</Button>
          </form>
        </CardContent></Card>
        {snapshot.modifier_groups.map((group) => (
          <EntityCard key={group.id} title={group.name} code={group.code} status={group.lifecycle_status}>
            <p className="text-xs text-muted-foreground">
              {group.minimum_selections}–{group.maximum_selections} lựa chọn · {group.options.length} option
            </p>
            <EditNameForm
              value={group.name}
              busy={busy}
              onSave={(name) => runMutation(
                () => catalogMutation(
                  `/api/v1/brands/${brandId}/catalog/modifier-groups/${group.id}`,
                  "PATCH",
                  { name },
                  { version: group.lock_version }
                ),
                `Đã cập nhật Modifier Group ${group.code}.`
              )}
            />
            <LifecycleActions
              type="modifier-groups"
              recordId={group.id}
              status={group.lifecycle_status}
              version={group.lock_version}
              brandId={brandId}
              busy={busy}
              runMutation={runMutation}
            />
            {group.options.map((option) => (
              <div
                key={option.id}
                role="group"
                aria-label={`${option.name} ${option.code}`}
                className="space-y-3 rounded-md border p-3"
              >
                <div className="flex items-center justify-between gap-2">
                  <span>{option.name} <span className="font-mono text-xs text-muted-foreground">{option.code}</span></span>
                  <LifecycleBadge status={option.lifecycle_status} />
                </div>
                <EditNameForm
                  value={option.name}
                  busy={busy}
                  onSave={(name) => runMutation(
                    () => catalogMutation(
                      `/api/v1/brands/${brandId}/catalog/modifier-options/${option.id}`,
                      "PATCH",
                      { name },
                      { version: option.lock_version }
                    ),
                    `Đã cập nhật Modifier Option ${option.code}.`
                  )}
                />
                <LifecycleActions
                  type="modifier-options"
                  recordId={option.id}
                  status={option.lifecycle_status}
                  version={option.lock_version}
                  brandId={brandId}
                  busy={busy}
                  runMutation={runMutation}
                />
              </div>
            ))}
          </EntityCard>
        ))}
      </section>
    </div>
  )
}

export { CatalogModifierPanel }
