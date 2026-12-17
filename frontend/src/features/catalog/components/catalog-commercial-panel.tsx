import { useMemo, useState } from "react"
import { Eye, FileLock2, Plus, Send, Store } from "lucide-react"

import { Badge } from "@/components/ui/badge"
import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { Checkbox } from "@/components/ui/checkbox"
import { CatalogForm, SelectField, TextField } from "@/features/catalog/components/catalog-administration-controls"
import { formatVnd } from "@/features/pos/lib/format-vnd"
import { operationalStatusLabel } from "@/lib/operational-status"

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
          <h2 className="text-section font-semibold">Phiên bản giá</h2>
          <Card size="sm">
            <CardHeader>
              <CardTitle>Tạo giá nháp</CardTitle>
              <CardDescription>Số tiền VND nguyên; không dùng giá thay thế.</CardDescription>
            </CardHeader>
            <CardContent>
              <CatalogForm
                className="grid gap-3 sm:grid-cols-2"
                onSubmit={(form) => {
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
                    label="Biến thể"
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
                <Button className="sm:col-span-2" disabled={busy}>
                  <Plus aria-hidden="true" />Tạo giá nháp
                </Button>
              </CatalogForm>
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
                      {operationalStatusLabel(price.lifecycle_status)}
                    </Badge>
                    {price.lifecycle_status === "draft" && (
                      <Button
                        size="sm"
                        variant="outline"
                        disabled={busy}
                        onClick={() => void mutations.submitPrice(price.id, price.lock_version)}
                      >
                        <Send aria-hidden="true" />Gửi duyệt
                      </Button>
                    )}
                    {price.lifecycle_status === "submitted" && (
                      <Button size="sm" variant="outline" disabled title="Cần quyết định của Chủ sở hữu">
                        <FileLock2 aria-hidden="true" />Công bố bị khóa
                      </Button>
                    )}
                    {price.lifecycle_status === "published" && (
                      <Button size="sm" variant="outline" disabled title="Cần quyết định của Chủ sở hữu">
                        <FileLock2 aria-hidden="true" />Hủy bị khóa
                      </Button>
                    )}
                  </div>
                  {(price.lifecycle_status === "draft" || price.lifecycle_status === "submitted") && (
                    <CatalogForm
                      className="flex w-full flex-col gap-2 sm:flex-row"
                      onSubmit={(form) => {
                        const reason = String(form.get("reason") ?? "")
                        void mutations.cancelPrice(price.id, reason, price.lock_version)
                      }}
                    >
                      <div className="flex-1"><TextField name="reason" label="Lý do hủy giá" labelClassName="sr-only" /></div>
                      <Button type="submit" size="sm" variant="outline" disabled={busy}>Hủy</Button>
                    </CatalogForm>
                  )}
                  <details className="w-full rounded-md border border-border px-3 py-2 text-xs">
                    <summary className="cursor-pointer font-medium">Nguồn gốc và bằng chứng công bố</summary>
                    <dl className="mt-2 grid gap-1.5 text-muted-foreground sm:grid-cols-[10rem_minmax(0,1fr)]">
                      <dt>Phiên bản giá</dt><dd className="break-all font-mono">{price.id}</dd>
                      <dt>Yêu cầu tạo</dt><dd className="break-all font-mono">{price.creation_request_id}</dd>
                      <dt>Tác nhân tạo</dt>
                      <dd className="break-all font-mono">{price.created_by_actor_id ?? "Chưa xác minh người tạo lịch sử"}</dd>
                      <dt>Đã gửi duyệt</dt><dd>{formatEvidenceTime(price.submitted_at)}</dd>
                      <dt>Đã công bố</dt><dd>{formatEvidenceTime(price.published_at)}</dd>
                      <dt>Đã hủy</dt><dd>{formatEvidenceTime(price.cancelled_at)}</dd>
                      <dt>Quyết định công bố</dt>
                      <dd className="break-all font-mono">{price.publication_decision_reference ?? "Chưa ghi nhận"}</dd>
                    </dl>
                  </details>
                </CardContent>
              </Card>
            ))}
          </div>
        </section>

        <section className="space-y-3">
          <h2 className="text-section font-semibold">Danh sách hàng tại Chi nhánh</h2>
          <Card size="sm">
            <CardHeader>
              <CardTitle>Công bố thực đơn</CardTitle>
              <CardDescription>
                {snapshot.branch_menu
                  ? `${operationalStatusLabel(snapshot.branch_menu.publication_status)} · phiên bản ${snapshot.branch_menu.publication_revision}`
                  : "Chưa có thực đơn"}
              </CardDescription>
            </CardHeader>
            <CardContent className="flex flex-wrap gap-2">
              <Button
                disabled={busy}
                onClick={() => void mutations.publishMenu(snapshot.branch_menu?.lock_version)}
              >
                <Store aria-hidden="true" />Công bố thực đơn
              </Button>
              <Button type="button" variant="outline" disabled={busy} onClick={() => void previewMenu()}>
                <Eye aria-hidden="true" />Xem trước dữ liệu thật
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
  if (status === "future_actor_bound") return "Đã xác minh người tạo · gắn tác nhân"
  if (status === "historical_actor_verified") return "Đã xác minh người tạo · lịch sử"
  return "Chưa xác minh người tạo · lịch sử"
}

function formatEvidenceTime(value: string | null) {
  if (!value) return "Chưa ghi nhận"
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
    <Card size="sm" role="group" aria-label={`Danh sách hàng ${variantName}`}>
      <CardContent className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <p className="font-medium">{variantName}</p>
          <p className="text-xs text-muted-foreground">
            {included ? (available ? "Đã đưa vào · có sẵn" : "Đã đưa vào · hết hàng") : "Chưa đưa vào"}
          </p>
        </div>
        <div className="flex items-center gap-3">
          <label className="flex items-center gap-2 text-sm">
            <Checkbox
              checked={included}
              disabled={busy}
              onCheckedChange={(checked) => void update(checked === true, checked === true ? available : false)}
            />
            Đưa vào
          </label>
          <label className="flex items-center gap-2 text-sm">
            <Checkbox
              checked={available}
              disabled={busy || !included}
              onCheckedChange={(checked) => void update(true, checked === true)}
            />
            Có sẵn
          </label>
        </div>
      </CardContent>
    </Card>
  )
}

function MenuPreview({ menu }: { menu: BranchCommercialMenu }) {
  return (
    <section className="space-y-3" aria-label="Xem trước thực đơn Chi nhánh">
      <div>
        <h2 className="text-section font-semibold">Bản xem trước chính thức</h2>
        <p className="text-sm text-muted-foreground">
          Khả năng bán và giá đến trực tiếp từ hợp đồng báo giá của máy chủ.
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
                  {item.sellable ? "Có thể bán" : "Không khả dụng"}
                </Badge>
              </div>
            </CardHeader>
            <CardContent>
              {item.price ? (
                <p className="numeric-data text-lg font-bold">{formatVnd(item.price.amount_minor)}</p>
              ) : (
                <p className="font-medium text-destructive">Chưa có giá công bố hiệu lực</p>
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

export { CatalogCommercialPanel }
