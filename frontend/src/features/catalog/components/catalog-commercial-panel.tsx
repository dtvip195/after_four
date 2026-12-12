import { useId, useMemo, useState } from "react"
import { Eye, FileLock2, Plus, Send, Store } from "lucide-react"

import { Badge } from "@/components/ui/badge"
import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { Checkbox } from "@/components/ui/checkbox"
import { Input } from "@/components/ui/input"
import { Label } from "@/components/ui/label"
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from "@/components/ui/select"
import { formatVnd } from "@/features/pos/lib/format-vnd"

import type { CatalogAdministrationMutations } from "@/features/catalog/hooks/use-catalog-administration-mutations"
import type {
  BranchAssortmentRecord,
  BranchCommercialMenu,
  CatalogAdministrationSnapshot,
} from "@/features/catalog/types/catalog"

type CatalogCommercialPanelProps = {
  snapshot: CatalogAdministrationSnapshot
  busy: boolean
  menu: BranchCommercialMenu | null
  mutations: CatalogAdministrationMutations
  previewMenu: () => Promise<void>
}

function CatalogCommercialPanel({
  snapshot,
  busy,
  menu,
  mutations,
  previewMenu,
}: CatalogCommercialPanelProps) {
  const [variantId, setVariantId] = useState("")
  const assortmentByVariant = useMemo(
    () => new Map(snapshot.branch_assortment.map((item) => [item.variant_id, item])),
    [snapshot.branch_assortment]
  )
  return (
    <div className="space-y-5">
      <div className="grid gap-5 xl:grid-cols-[minmax(0,1fr)_minmax(22rem,0.8fr)]">
        <section className="space-y-3">
          <h2 className="text-section font-semibold">Price Versions</h2>
          <Card size="sm">
            <CardHeader>
              <CardTitle>Tạo Draft Price</CardTitle>
              <CardDescription>VND integer minor units; không có fallback.</CardDescription>
            </CardHeader>
            <CardContent>
              <form
                className="grid gap-3 sm:grid-cols-2"
                onSubmit={(event) => {
                  event.preventDefault()
                  const form = new FormData(event.currentTarget)
                  const utcTime = String(form.get("effective_from"))
                  void mutations.createPrice(
                    variantId,
                    String(form.get("amount_minor")),
                    utcTime
                  )
                }}
              >
                <div className="sm:col-span-2">
                  <SelectField
                    label="Variant"
                    value={variantId}
                    onChange={setVariantId}
                    options={snapshot.variants.map((item) => ({
                      value: item.id,
                      label: `${item.name} · ${item.code}`,
                    }))}
                  />
                </div>
                <TextField
                  name="amount_minor"
                  label="Số tiền VND"
                  inputMode="numeric"
                  pattern="[1-9][0-9]*"
                />
                <TextField name="effective_from" label="Hiệu lực từ (UTC)" type="datetime-local" />
                <Button className="sm:col-span-2" disabled={busy || !variantId}>
                  <Plus aria-hidden="true" />Tạo Draft Price
                </Button>
              </form>
            </CardContent>
          </Card>
          <div className="space-y-2">
            {snapshot.price_versions.map((price) => (
              <Card key={price.id} size="sm">
                <CardContent className="flex flex-wrap items-center justify-between gap-3">
                  <div>
                    <p className="numeric-data font-semibold">{formatVnd(price.amount_minor)}</p>
                    <p className="text-xs text-muted-foreground">
                      {snapshot.variants.find((item) => item.id === price.variant_id)?.name ?? price.variant_id}
                      {" · "}
                      {new Date(price.effective_from).toLocaleString("vi-VN", { timeZone: "UTC" })} UTC
                    </p>
                    <p className="mt-1 text-xs font-medium">
                      {priceProvenanceLabel(price.creation_provenance_status)}
                    </p>
                  </div>
                  <div className="flex items-center gap-2">
                    <Badge variant={price.lifecycle_status === "published" ? "default" : "secondary"}>
                      {price.lifecycle_status}
                    </Badge>
                    {price.lifecycle_status === "draft" && (
                      <Button
                        size="sm"
                        variant="outline"
                        disabled={busy}
                        onClick={() => void mutations.submitPrice(price.id, price.lock_version)}
                      >
                        <Send aria-hidden="true" />Submit
                      </Button>
                    )}
                    {price.lifecycle_status === "submitted" && (
                      <Button size="sm" variant="outline" disabled title="Owner decision required">
                        <FileLock2 aria-hidden="true" />Publish bị khóa
                      </Button>
                    )}
                    {price.lifecycle_status === "published" && (
                      <Button size="sm" variant="outline" disabled title="Owner decision required">
                        <FileLock2 aria-hidden="true" />Cancel bị khóa
                      </Button>
                    )}
                  </div>
                  {(price.lifecycle_status === "draft" || price.lifecycle_status === "submitted") && (
                    <form
                      className="flex w-full flex-col gap-2 sm:flex-row"
                      onSubmit={(event) => {
                        event.preventDefault()
                        const reason = String(new FormData(event.currentTarget).get("reason") ?? "")
                        void mutations.cancelPrice(price.id, reason, price.lock_version)
                      }}
                    >
                      <Label className="sr-only" htmlFor={`cancel-price-${price.id}`}>Lý do cancel Price</Label>
                      <Input id={`cancel-price-${price.id}`} name="reason" placeholder="Lý do cancel" required />
                      <Button type="submit" size="sm" variant="outline" disabled={busy}>Cancel</Button>
                    </form>
                  )}
                  <details className="w-full rounded-md border border-border px-3 py-2 text-xs">
                    <summary className="cursor-pointer font-medium">Provenance &amp; publication evidence</summary>
                    <dl className="mt-2 grid gap-1.5 text-muted-foreground sm:grid-cols-[10rem_minmax(0,1fr)]">
                      <dt>Price Version</dt><dd className="break-all font-mono">{price.id}</dd>
                      <dt>Creation request</dt><dd className="break-all font-mono">{price.creation_request_id}</dd>
                      <dt>Creator actor</dt>
                      <dd className="break-all font-mono">{price.created_by_actor_id ?? "Historical creator unverified"}</dd>
                      <dt>Submitted</dt><dd>{formatEvidenceTime(price.submitted_at)}</dd>
                      <dt>Published</dt><dd>{formatEvidenceTime(price.published_at)}</dd>
                      <dt>Cancelled</dt><dd>{formatEvidenceTime(price.cancelled_at)}</dd>
                      <dt>Publication decision</dt>
                      <dd className="break-all font-mono">{price.publication_decision_reference ?? "Not recorded"}</dd>
                    </dl>
                  </details>
                </CardContent>
              </Card>
            ))}
          </div>
        </section>

        <section className="space-y-3">
          <h2 className="text-section font-semibold">Branch assortment</h2>
          <Card size="sm">
            <CardHeader>
              <CardTitle>Menu publication</CardTitle>
              <CardDescription>
                {snapshot.branch_menu
                  ? `${snapshot.branch_menu.publication_status} · revision ${snapshot.branch_menu.publication_revision}`
                  : "Chưa có menu"}
              </CardDescription>
            </CardHeader>
            <CardContent className="flex flex-wrap gap-2">
              <Button
                disabled={busy}
                onClick={() => void mutations.publishMenu(snapshot.branch_menu?.lock_version)}
              >
                <Store aria-hidden="true" />Publish menu
              </Button>
              <Button type="button" variant="outline" disabled={busy} onClick={() => void previewMenu()}>
                <Eye aria-hidden="true" />Preview thật
              </Button>
            </CardContent>
          </Card>
          {snapshot.variants.map((variant) => {
            const assortment = assortmentByVariant.get(variant.id)
            return (
              <AssortmentRow
                key={variant.id}
                variantName={variant.name}
                assortment={assortment}
                busy={busy}
                update={(included, available) => mutations.upsertAssortment({
                  variantId: variant.id,
                  included,
                  available,
                  position: variant.position,
                  version: assortment?.lock_version,
                  variantName: variant.name,
                })}
              />
            )
          })}
        </section>
      </div>
      {menu && <MenuPreview menu={menu} />}
    </div>
  )
}

function priceProvenanceLabel(status: CatalogAdministrationSnapshot["price_versions"][number]["creation_provenance_status"]) {
  if (status === "future_actor_bound") return "Creator verified · actor-bound"
  if (status === "historical_actor_verified") return "Creator verified · historical"
  return "Creator unverified · historical"
}

function formatEvidenceTime(value: string | null) {
  if (!value) return "Not recorded"
  return new Date(value).toLocaleString("vi-VN", { timeZone: "UTC" }) + " UTC"
}

function AssortmentRow({
  variantName,
  assortment,
  busy,
  update,
}: {
  variantName: string
  assortment: BranchAssortmentRecord | undefined
  busy: boolean
  update: (included: boolean, available: boolean) => Promise<void>
}) {
  const included = assortment?.included ?? false
  const available = assortment?.available ?? false
  return (
    <Card size="sm" role="group" aria-label={`Assortment ${variantName}`}>
      <CardContent className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <p className="font-medium">{variantName}</p>
          <p className="text-xs text-muted-foreground">
            {included ? (available ? "Included · available" : "Included · unavailable") : "Not included"}
          </p>
        </div>
        <div className="flex items-center gap-3">
          <label className="flex items-center gap-2 text-sm">
            <Checkbox
              checked={included}
              disabled={busy}
              onCheckedChange={(checked) => void update(checked === true, checked === true ? available : false)}
            />
            Included
          </label>
          <label className="flex items-center gap-2 text-sm">
            <Checkbox
              checked={available}
              disabled={busy || !included}
              onCheckedChange={(checked) => void update(true, checked === true)}
            />
            Available
          </label>
        </div>
      </CardContent>
    </Card>
  )
}

function MenuPreview({ menu }: { menu: BranchCommercialMenu }) {
  return (
    <section className="space-y-3" aria-label="Branch menu preview">
      <div>
        <h2 className="text-section font-semibold">Authoritative preview</h2>
        <p className="text-sm text-muted-foreground">
          Sellability và Price đến trực tiếp từ server quote contract.
        </p>
      </div>
      <div className="grid gap-3 md:grid-cols-2 xl:grid-cols-3">
        {menu.items.map((item) => (
          <Card key={item.variant_id} size="sm">
            <CardHeader>
              <div className="flex justify-between gap-2">
                <div>
                  <CardTitle>{item.product.name}</CardTitle>
                  <CardDescription>{item.variant_name} · {item.category.name}</CardDescription>
                </div>
                <Badge variant={item.sellable ? "default" : "secondary"}>
                  {item.sellable ? "Sellable" : "Unavailable"}
                </Badge>
              </div>
            </CardHeader>
            <CardContent>
              {item.price ? (
                <p className="numeric-data text-lg font-bold">{formatVnd(item.price.amount_minor)}</p>
              ) : (
                <p className="font-medium text-destructive">Chưa có giá published hiệu lực</p>
              )}
              {item.rejection_reasons.length > 0 && (
                <p className="mt-2 text-xs text-muted-foreground">
                  {item.rejection_reasons.join(" · ")}
                </p>
              )}
            </CardContent>
          </Card>
        ))}
      </div>
    </section>
  )
}

function TextField({
  name,
  label,
  type = "text",
  inputMode,
  pattern,
}: {
  name: string
  label: string
  type?: string
  inputMode?: "numeric"
  pattern?: string
}) {
  const id = useId()
  return (
    <div className="space-y-1.5">
      <Label htmlFor={id}>{label}</Label>
      <Input id={id} name={name} type={type} inputMode={inputMode} pattern={pattern} required />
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
        <SelectTrigger id={id} className="w-full">
          <SelectValue placeholder={`Chọn ${label}`} />
        </SelectTrigger>
        <SelectContent>
          {options.map((option) => (
            <SelectItem key={option.value} value={option.value}>{option.label}</SelectItem>
          ))}
        </SelectContent>
      </Select>
    </div>
  )
}

export { CatalogCommercialPanel }
