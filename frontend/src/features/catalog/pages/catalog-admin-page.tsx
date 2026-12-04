import { useCallback, useEffect, useId, useMemo, useState } from "react"
import {
  Archive,
  CircleDollarSign,
  Eye,
  FileLock2,
  Layers3,
  Plus,
  RefreshCw,
  Send,
  Settings2,
  Store,
} from "lucide-react"

import { Alert, AlertDescription, AlertTitle } from "@/components/ui/alert"
import { Badge } from "@/components/ui/badge"
import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { Checkbox } from "@/components/ui/checkbox"
import { Input } from "@/components/ui/input"
import { Label } from "@/components/ui/label"
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from "@/components/ui/select"
import { Tabs, TabsContent, TabsList, TabsTrigger } from "@/components/ui/tabs"
import { Textarea } from "@/components/ui/textarea"
import { CatalogContextPanel } from "@/features/catalog/components/catalog-context-panel"
import { CatalogFeedback } from "@/features/catalog/components/catalog-feedback"
import { LifecycleBadge } from "@/features/catalog/components/lifecycle-badge"
import {
  catalogMutation,
  readBranchMenu,
  readCatalogAdministration,
} from "@/features/catalog/catalog-api"
import { useCatalogContexts } from "@/features/catalog/hooks/use-catalog-contexts"
import { ApiError } from "@/lib/api-client"

import type {
  BranchAssortmentRecord,
  BranchCommercialMenu,
  CatalogAdministrationSnapshot,
  LifecycleStatus,
} from "@/features/catalog/types/catalog"
import type { ReactNode } from "react"

function toApiError(caught: unknown) {
  return caught instanceof ApiError
    ? caught
    : new ApiError(500, { error: { message: "Không thể hoàn tất yêu cầu." } })
}

function utcDatetimeLocalToIso(value: string) {
  const utcWallTime = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}$/.test(value)
    ? `${value}:00.000Z`
    : `${value}Z`

  return new Date(utcWallTime).toISOString()
}

function CatalogAdminPage() {
  const contexts = useCatalogContexts()
  const [brandId, setBrandId] = useState("")
  const [branchId, setBranchId] = useState("")
  const [snapshot, setSnapshot] = useState<CatalogAdministrationSnapshot | null>(null)
  const [menu, setMenu] = useState<BranchCommercialMenu | null>(null)
  const [loading, setLoading] = useState(false)
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<ApiError | null>(null)
  const [success, setSuccess] = useState<string | null>(null)

  const selectedBrand = contexts.directory?.brands.find((brand) => brand.id === brandId)

  useEffect(() => {
    if (!brandId && contexts.directory?.brands[0]) {
      const firstBrandId = contexts.directory.brands[0].id
      queueMicrotask(() => setBrandId(firstBrandId))
    }
  }, [brandId, contexts.directory])

  useEffect(() => {
    if (!selectedBrand) {
      queueMicrotask(() => setBranchId(""))
      return
    }
    if (!selectedBrand.branches.some((branch) => branch.id === branchId)) {
      const firstBranchId = selectedBrand.branches[0]?.id ?? ""
      queueMicrotask(() => setBranchId(firstBranchId))
    }
  }, [branchId, selectedBrand])

  const reload = useCallback(async () => {
    if (!brandId || !branchId) return
    setLoading(true)
    setError(null)
    try {
      setSnapshot(await readCatalogAdministration(brandId, branchId))
    } catch (caught: unknown) {
      setSnapshot(null)
      setError(toApiError(caught))
    } finally {
      setLoading(false)
    }
  }, [brandId, branchId])

  useEffect(() => {
    queueMicrotask(() => void reload())
  }, [reload])

  const runMutation = useCallback(
    async (action: () => Promise<unknown>, message: string) => {
      setBusy(true)
      setError(null)
      setSuccess(null)
      try {
        await action()
        setSuccess(message)
        await reload()
      } catch (caught: unknown) {
        setError(toApiError(caught))
      } finally {
        setBusy(false)
      }
    },
    [reload]
  )

  const previewMenu = useCallback(async () => {
    if (!branchId) return
    setBusy(true)
    setError(null)
    try {
      setMenu(await readBranchMenu(branchId))
    } catch (caught: unknown) {
      setMenu(null)
      setError(toApiError(caught))
    } finally {
      setBusy(false)
    }
  }, [branchId])

  return (
    <div className="space-y-6">
      <header className="flex flex-col gap-3 sm:flex-row sm:items-end sm:justify-between">
        <div>
          <p className="text-meta font-bold tracking-label text-brand-clay">CATALOG · COMMERCIAL AUTHORITY</p>
          <h1 className="mt-1 text-page font-bold tracking-heading">Menu thương mại</h1>
          <p className="mt-1 max-w-3xl text-sm text-muted-foreground">
            Quản trị Catalog, Price Version và Branch assortment bằng dữ liệu API thật.
          </p>
        </div>
        <Button type="button" variant="outline" onClick={() => void reload()} disabled={loading || !branchId}>
          <RefreshCw aria-hidden="true" className={loading ? "animate-spin" : ""} /> Làm mới
        </Button>
      </header>

      <CatalogContextPanel
        directory={contexts.directory}
        loading={contexts.loading}
        error={contexts.error}
        brandId={brandId}
        branchId={branchId}
        onBrandChange={(value) => {
          setBrandId(value)
          setSnapshot(null)
          setMenu(null)
        }}
        onBranchChange={(value) => {
          setBranchId(value)
          setSnapshot(null)
          setMenu(null)
        }}
        onRetry={() => void contexts.reload()}
      />

      <CatalogFeedback error={error} success={success} />

      {snapshot && (
        <>
          <PolicyGates snapshot={snapshot} />
          <CollectionBoundsNotice snapshot={snapshot} />
          <Tabs defaultValue="master" className="gap-4">
            <TabsList className="h-auto w-full justify-start overflow-x-auto p-1">
              <TabsTrigger value="master"><Layers3 aria-hidden="true" /> Master data</TabsTrigger>
              <TabsTrigger value="modifiers"><Settings2 aria-hidden="true" /> Modifiers</TabsTrigger>
              <TabsTrigger value="commercial"><CircleDollarSign aria-hidden="true" /> Pricing & Branch</TabsTrigger>
            </TabsList>
            <TabsContent value="master">
              <MasterDataPanel
                snapshot={snapshot}
                brandId={brandId}
                busy={busy}
                runMutation={runMutation}
              />
            </TabsContent>
            <TabsContent value="modifiers">
              <ModifierPanel
                snapshot={snapshot}
                brandId={brandId}
                busy={busy}
                runMutation={runMutation}
              />
            </TabsContent>
            <TabsContent value="commercial">
              <CommercialPanel
                snapshot={snapshot}
                brandId={brandId}
                branchId={branchId}
                busy={busy}
                menu={menu}
                runMutation={runMutation}
                previewMenu={previewMenu}
              />
            </TabsContent>
          </Tabs>
        </>
      )}

      {!snapshot && !loading && !error && brandId && branchId && (
        <Card><CardContent className="py-8 text-center text-muted-foreground">Không có dữ liệu Catalog để hiển thị.</CardContent></Card>
      )}
    </div>
  )
}

function PolicyGates({ snapshot }: { snapshot: CatalogAdministrationSnapshot }) {
  return (
    <Alert className="border-warning-foreground/20 bg-warning text-warning-foreground">
      <FileLock2 aria-hidden="true" />
      <AlertTitle>Hai chính sách vẫn cần Owner quyết định</AlertTitle>
      <AlertDescription>
        Product lifecycle và Price publication đang bị khóa an toàn. Draft Price không phải giá bán;
        quyết định còn thiếu: <code>{snapshot.policy_gates.price_publication_decision}</code>.
      </AlertDescription>
    </Alert>
  )
}

function CollectionBoundsNotice({ snapshot }: { snapshot: CatalogAdministrationSnapshot }) {
  if (snapshot.collection_bounds.truncated.length === 0) return null
  return (
    <Alert>
      <AlertTitle>Danh sách đã đạt giới hạn an toàn</AlertTitle>
      <AlertDescription>
        Tải lại theo phạm vi hẹp hơn trước khi chỉnh sửa: {snapshot.collection_bounds.truncated.join(", ")}.
      </AlertDescription>
    </Alert>
  )
}

type RunMutation = (action: () => Promise<unknown>, message: string) => Promise<void>

function MasterDataPanel({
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
  return (
    <div className="grid gap-5 xl:grid-cols-3">
      <EntityColumn title="Categories" description="Tổ chức cấp cao của menu.">
        <CreateCategoryForm brandId={brandId} busy={busy} runMutation={runMutation} />
        {snapshot.categories.map((category) => (
          <EntityCard key={category.id} title={category.name} code={category.code} status={category.lifecycle_status}>
            <EditNameForm
              value={category.name}
              busy={busy}
              onSave={(name) => runMutation(
                () => catalogMutation(`/api/v1/brands/${brandId}/catalog/categories/${category.id}`, "PATCH", { name }, { version: category.lock_version }),
                `Đã cập nhật Category ${category.code}.`
              )}
            />
            <LifecycleActions
              type="categories"
              recordId={category.id}
              status={category.lifecycle_status}
              version={category.lock_version}
              brandId={brandId}
              busy={busy}
              runMutation={runMutation}
            />
          </EntityCard>
        ))}
      </EntityColumn>

      <EntityColumn title="Products" description="Product lifecycle chờ Owner policy.">
        <CreateProductForm snapshot={snapshot} brandId={brandId} busy={busy} runMutation={runMutation} />
        {snapshot.products.map((product) => (
          <EntityCard key={product.id} title={product.name} code={product.code} status={product.lifecycle_status}>
            <EditNameForm
              value={product.name}
              busy={busy}
              onSave={(name) => runMutation(
                () => catalogMutation(`/api/v1/brands/${brandId}/catalog/products/${product.id}`, "PATCH", { name }, { version: product.lock_version }),
                `Đã cập nhật Product ${product.code}.`
              )}
            />
            <p className="text-xs text-muted-foreground">Lifecycle bị khóa bởi ODB-CAT-39; không có nút giả lập.</p>
          </EntityCard>
        ))}
      </EntityColumn>

      <EntityColumn title="Variants" description="Đơn vị sellable và gắn Price.">
        <CreateVariantForm snapshot={snapshot} brandId={brandId} busy={busy} runMutation={runMutation} />
        {snapshot.variants.map((variant) => (
          <EntityCard key={variant.id} title={variant.name} code={variant.code} status={variant.lifecycle_status}>
            <EditNameForm
              value={variant.name}
              busy={busy}
              onSave={(name) => runMutation(
                () => catalogMutation(`/api/v1/brands/${brandId}/catalog/variants/${variant.id}`, "PATCH", { name }, { version: variant.lock_version }),
                `Đã cập nhật Variant ${variant.code}.`
              )}
            />
            <LifecycleActions
              type="variants"
              recordId={variant.id}
              status={variant.lifecycle_status}
              version={variant.lock_version}
              brandId={brandId}
              busy={busy}
              runMutation={runMutation}
            />
          </EntityCard>
        ))}
      </EntityColumn>
    </div>
  )
}

function EntityColumn({ title, description, children }: { title: string; description: string; children: ReactNode }) {
  return (
    <section className="space-y-3" aria-label={title}>
      <div><h2 className="text-section font-semibold">{title}</h2><p className="text-sm text-muted-foreground">{description}</p></div>
      {children}
    </section>
  )
}

function EntityCard({ title, code, status, children }: { title: string; code: string; status: LifecycleStatus; children: ReactNode }) {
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

function EditNameForm({ value, busy, onSave }: { value: string; busy: boolean; onSave: (name: string) => Promise<void> }) {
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

function CreateCategoryForm({ brandId, busy, runMutation }: { brandId: string; busy: boolean; runMutation: RunMutation }) {
  return <SimpleCreateForm title="Tạo Category" fields={["code", "name"]} busy={busy} onSubmit={(data) => runMutation(
    () => catalogMutation(`/api/v1/brands/${brandId}/catalog/categories`, "POST", data),
    "Đã tạo Category ở trạng thái Draft."
  )} />
}

function CreateProductForm({ snapshot, brandId, busy, runMutation }: { snapshot: CatalogAdministrationSnapshot; brandId: string; busy: boolean; runMutation: RunMutation }) {
  const [categoryId, setCategoryId] = useState("")
  return (
    <Card size="sm"><CardHeader><CardTitle>Tạo Product</CardTitle></CardHeader><CardContent>
      <form className="space-y-3" onSubmit={(event) => {
        event.preventDefault()
        const form = new FormData(event.currentTarget)
        void runMutation(
          () => catalogMutation(`/api/v1/brands/${brandId}/catalog/products`, "POST", { category_id: categoryId, code: form.get("code"), name: form.get("name") }),
          "Đã tạo Product ở trạng thái Draft."
        )
      }}>
        <SelectField label="Category" value={categoryId} onChange={setCategoryId} options={snapshot.categories.map((item) => ({ value: item.id, label: item.name }))} />
        <TextField name="code" label="Code" /><TextField name="name" label="Tên" />
        <Button disabled={busy || !categoryId}><Plus aria-hidden="true" />Tạo Product</Button>
      </form>
    </CardContent></Card>
  )
}

function CreateVariantForm({ snapshot, brandId, busy, runMutation }: { snapshot: CatalogAdministrationSnapshot; brandId: string; busy: boolean; runMutation: RunMutation }) {
  const [productId, setProductId] = useState("")
  return (
    <Card size="sm"><CardHeader><CardTitle>Tạo Variant</CardTitle></CardHeader><CardContent>
      <form className="space-y-3" onSubmit={(event) => {
        event.preventDefault()
        const form = new FormData(event.currentTarget)
        void runMutation(
          () => catalogMutation(`/api/v1/brands/${brandId}/catalog/variants`, "POST", { product_id: productId, code: form.get("code"), name: form.get("name"), customer_visible: false }),
          "Đã tạo Variant ở trạng thái Draft."
        )
      }}>
        <SelectField label="Product" value={productId} onChange={setProductId} options={snapshot.products.map((item) => ({ value: item.id, label: item.name }))} />
        <TextField name="code" label="Code" /><TextField name="name" label="Tên" />
        <Button disabled={busy || !productId}><Plus aria-hidden="true" />Tạo Variant</Button>
      </form>
    </CardContent></Card>
  )
}

function SimpleCreateForm({ title, fields, busy, onSubmit }: { title: string; fields: string[]; busy: boolean; onSubmit: (data: Record<string, unknown>) => Promise<void> }) {
  return (
    <Card size="sm"><CardHeader><CardTitle>{title}</CardTitle></CardHeader><CardContent>
      <form className="space-y-3" onSubmit={(event) => {
        event.preventDefault()
        const form = new FormData(event.currentTarget)
        void onSubmit(Object.fromEntries(fields.map((field) => [field, form.get(field)])))
      }}>
        {fields.map((field) => <TextField key={field} name={field} label={field === "code" ? "Code" : "Tên"} />)}
        <Button disabled={busy}><Plus aria-hidden="true" />Tạo</Button>
      </form>
    </CardContent></Card>
  )
}

function LifecycleActions({ type, recordId, status, version, brandId, busy, runMutation }: { type: "categories" | "variants" | "modifier-groups" | "modifier-options"; recordId: string; status: LifecycleStatus; version: number; brandId: string; busy: boolean; runMutation: RunMutation }) {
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
            <Button key={action} type="button" size="sm" variant="outline" disabled={busy || (needsReason && !reason.trim())} onClick={() => void runMutation(
              () => catalogMutation(`/api/v1/brands/${brandId}/catalog/${type}/${recordId}/transitions`, "POST", { action, reason: needsReason ? reason : undefined }, { version }),
              `Đã áp dụng chuyển trạng thái ${action}.`
            )}>
              {action === "archive" && <Archive aria-hidden="true" />}{action}
            </Button>
          )
        })}
      </div>
    </div>
  )
}

function ModifierPanel({ snapshot, brandId, busy, runMutation }: { snapshot: CatalogAdministrationSnapshot; brandId: string; busy: boolean; runMutation: RunMutation }) {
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
            event.preventDefault(); const form = new FormData(event.currentTarget)
            void runMutation(() => catalogMutation(`/api/v1/brands/${brandId}/catalog/modifier-groups`, "POST", {
              code: form.get("code"), name: form.get("name"), minimum_selections: Number(form.get("minimum")), maximum_selections: Number(form.get("maximum")),
            }), "Đã tạo Modifier Group ở trạng thái Draft.")
          }}>
            <TextField name="code" label="Group code" /><TextField name="name" label="Tên Group" />
            <TextField name="minimum" label="Minimum" type="number" defaultValue="0" />
            <TextField name="maximum" label="Maximum" type="number" defaultValue="1" />
            <Button className="sm:col-span-2" disabled={busy}><Plus aria-hidden="true" />Tạo Group</Button>
          </form>
        </CardContent></Card>
        <Card size="sm"><CardContent>
          <form className="space-y-3 pt-1" onSubmit={(event) => {
            event.preventDefault(); const form = new FormData(event.currentTarget)
            void runMutation(() => catalogMutation(`/api/v1/brands/${brandId}/catalog/modifier-options`, "POST", { modifier_group_id: groupId, code: form.get("code"), name: form.get("name") }), "Đã tạo Modifier Option ở trạng thái Draft.")
          }}>
            <SelectField label="Group" value={groupId} onChange={setGroupId} options={snapshot.modifier_groups.map((item) => ({ value: item.id, label: item.name }))} />
            <TextField name="code" label="Option code" /><TextField name="name" label="Tên Option" />
            <Button disabled={busy || !groupId}><Plus aria-hidden="true" />Tạo Option</Button>
          </form>
        </CardContent></Card>
      </section>
      <section className="space-y-3" aria-label="Applicability">
        <h2 className="text-section font-semibold">Applicability</h2>
        <Card size="sm"><CardContent>
          <form className="space-y-3 pt-1" onSubmit={(event) => {
            event.preventDefault(); const form = new FormData(event.currentTarget)
            void runMutation(() => catalogMutation(`/api/v1/brands/${brandId}/catalog/modifier-applications`, "PUT", {
              modifier_group_id: groupId, product_id: productId, variant_id: variantId === "all" ? null : variantId, enabled: applicationEnabled, position: Number(form.get("position")),
            }), "Đã cập nhật phạm vi Modifier.")
          }}>
            <SelectField label="Group" value={groupId} onChange={setGroupId} options={snapshot.modifier_groups.map((item) => ({ value: item.id, label: item.name }))} />
            <SelectField label="Product" value={productId} onChange={(value) => { setProductId(value); setVariantId("all") }} options={snapshot.products.map((item) => ({ value: item.id, label: item.name }))} />
            <SelectField label="Variant (tùy chọn)" value={variantId} onChange={setVariantId} options={[{ value: "all", label: "Tất cả Variant của Product" }, ...snapshot.variants.filter((item) => item.product_id === productId).map((item) => ({ value: item.id, label: item.name }))]} />
            <TextField name="position" label="Thứ tự" type="number" defaultValue="0" />
            <label className="flex min-h-target items-center gap-2 text-sm"><Checkbox checked={applicationEnabled} onCheckedChange={(checked) => setApplicationEnabled(checked === true)} />Enabled</label>
            <Button disabled={busy || !groupId || !productId}><Settings2 aria-hidden="true" />Áp dụng Group</Button>
          </form>
        </CardContent></Card>
        {snapshot.modifier_groups.map((group) => (
          <EntityCard key={group.id} title={group.name} code={group.code} status={group.lifecycle_status}>
            <p className="text-xs text-muted-foreground">{group.minimum_selections}–{group.maximum_selections} lựa chọn · {group.options.length} option</p>
            <EditNameForm value={group.name} busy={busy} onSave={(name) => runMutation(
              () => catalogMutation(`/api/v1/brands/${brandId}/catalog/modifier-groups/${group.id}`, "PATCH", { name }, { version: group.lock_version }),
              `Đã cập nhật Modifier Group ${group.code}.`
            )} />
            <LifecycleActions type="modifier-groups" recordId={group.id} status={group.lifecycle_status} version={group.lock_version} brandId={brandId} busy={busy} runMutation={runMutation} />
            {group.options.map((option) => (
              <div key={option.id} role="group" aria-label={`${option.name} ${option.code}`} className="space-y-3 rounded-md border p-3">
                <div className="flex items-center justify-between gap-2">
                  <span>{option.name} <span className="font-mono text-xs text-muted-foreground">{option.code}</span></span>
                  <LifecycleBadge status={option.lifecycle_status} />
                </div>
                <EditNameForm value={option.name} busy={busy} onSave={(name) => runMutation(
                  () => catalogMutation(`/api/v1/brands/${brandId}/catalog/modifier-options/${option.id}`, "PATCH", { name }, { version: option.lock_version }),
                  `Đã cập nhật Modifier Option ${option.code}.`
                )} />
                <LifecycleActions type="modifier-options" recordId={option.id} status={option.lifecycle_status} version={option.lock_version} brandId={brandId} busy={busy} runMutation={runMutation} />
              </div>
            ))}
          </EntityCard>
        ))}
      </section>
    </div>
  )
}

function CommercialPanel({ snapshot, brandId, branchId, busy, menu, runMutation, previewMenu }: { snapshot: CatalogAdministrationSnapshot; brandId: string; branchId: string; busy: boolean; menu: BranchCommercialMenu | null; runMutation: RunMutation; previewMenu: () => Promise<void> }) {
  const [variantId, setVariantId] = useState("")
  const assortmentByVariant = useMemo(() => new Map(snapshot.branch_assortment.map((item) => [item.variant_id, item])), [snapshot.branch_assortment])
  return (
    <div className="space-y-5">
      <div className="grid gap-5 xl:grid-cols-[minmax(0,1fr)_minmax(22rem,0.8fr)]">
        <section className="space-y-3">
          <h2 className="text-section font-semibold">Price Versions</h2>
          <Card size="sm"><CardHeader><CardTitle>Tạo Draft Price</CardTitle><CardDescription>VND integer minor units; không có fallback.</CardDescription></CardHeader><CardContent>
            <form className="grid gap-3 sm:grid-cols-2" onSubmit={(event) => {
              event.preventDefault(); const form = new FormData(event.currentTarget); const utcTime = String(form.get("effective_from"))
              void runMutation(() => catalogMutation(`/api/v1/brands/${brandId}/branches/${branchId}/catalog/price-versions`, "POST", {
                variant_id: variantId, amount_minor: Number(form.get("amount_minor")), effective_from: utcDatetimeLocalToIso(utcTime),
              }, { idempotencyKey: crypto.randomUUID() }), "Đã tạo Draft Price; giá chưa được bán.")
            }}>
              <div className="sm:col-span-2"><SelectField label="Variant" value={variantId} onChange={setVariantId} options={snapshot.variants.map((item) => ({ value: item.id, label: `${item.name} · ${item.code}` }))} /></div>
              <TextField name="amount_minor" label="Số tiền VND" type="number" />
              <TextField name="effective_from" label="Hiệu lực từ (UTC)" type="datetime-local" />
              <Button className="sm:col-span-2" disabled={busy || !variantId}><Plus aria-hidden="true" />Tạo Draft Price</Button>
            </form>
          </CardContent></Card>
          <div className="space-y-2">
            {snapshot.price_versions.map((price) => (
              <Card key={price.id} size="sm"><CardContent className="flex flex-wrap items-center justify-between gap-3">
                <div>
                  <p className="numeric-data font-semibold">{new Intl.NumberFormat("vi-VN").format(price.amount_minor)} ₫</p>
                  <p className="text-xs text-muted-foreground">{snapshot.variants.find((item) => item.id === price.variant_id)?.name ?? price.variant_id} · {new Date(price.effective_from).toLocaleString("vi-VN", { timeZone: "UTC" })} UTC</p>
                </div>
                <div className="flex items-center gap-2">
                  <Badge variant={price.lifecycle_status === "published" ? "default" : "secondary"}>{price.lifecycle_status}</Badge>
                  {price.lifecycle_status === "draft" && <Button size="sm" variant="outline" disabled={busy} onClick={() => void runMutation(
                    () => catalogMutation(`/api/v1/brands/${brandId}/branches/${branchId}/catalog/price-versions/${price.id}/submissions`, "POST", undefined, { version: price.lock_version }),
                    "Đã submit Price; vẫn chưa phải giá bán."
                  )}><Send aria-hidden="true" />Submit</Button>}
                  {price.lifecycle_status === "submitted" && <Button size="sm" variant="outline" disabled title="Owner decision required"><FileLock2 aria-hidden="true" />Publish bị khóa</Button>}
                  {price.lifecycle_status === "published" && <Button size="sm" variant="outline" disabled title="Owner decision required"><FileLock2 aria-hidden="true" />Cancel bị khóa</Button>}
                </div>
                {(price.lifecycle_status === "draft" || price.lifecycle_status === "submitted") && (
                  <form className="flex w-full flex-col gap-2 sm:flex-row" onSubmit={(event) => {
                    event.preventDefault()
                    const reason = String(new FormData(event.currentTarget).get("reason") ?? "")
                    void runMutation(
                      () => catalogMutation(`/api/v1/brands/${brandId}/branches/${branchId}/catalog/price-versions/${price.id}/cancellations`, "POST", { reason }, { version: price.lock_version }),
                      "Đã cancel Price chưa publish và giữ nguyên lịch sử."
                    )
                  }}>
                    <Label className="sr-only" htmlFor={`cancel-price-${price.id}`}>Lý do cancel Price</Label>
                    <Input id={`cancel-price-${price.id}`} name="reason" placeholder="Lý do cancel" required />
                    <Button type="submit" size="sm" variant="outline" disabled={busy}>Cancel</Button>
                  </form>
                )}
              </CardContent></Card>
            ))}
          </div>
        </section>

        <section className="space-y-3">
          <h2 className="text-section font-semibold">Branch assortment</h2>
          <Card size="sm"><CardHeader><CardTitle>Menu publication</CardTitle><CardDescription>{snapshot.branch_menu ? `${snapshot.branch_menu.publication_status} · revision ${snapshot.branch_menu.publication_revision}` : "Chưa có menu"}</CardDescription></CardHeader><CardContent className="flex flex-wrap gap-2">
            <Button disabled={busy} onClick={() => void runMutation(
              () => catalogMutation(`/api/v1/brands/${brandId}/branches/${branchId}/catalog/menu-publications`, "POST", undefined, snapshot.branch_menu ? { version: snapshot.branch_menu.lock_version } : {}),
              "Đã publish Branch menu sau khi máy chủ xác minh đầy đủ."
            )}><Store aria-hidden="true" />Publish menu</Button>
            <Button type="button" variant="outline" disabled={busy} onClick={() => void previewMenu()}><Eye aria-hidden="true" />Preview thật</Button>
          </CardContent></Card>
          {snapshot.variants.map((variant) => {
            const assortment = assortmentByVariant.get(variant.id)
            return <AssortmentRow key={variant.id} variantName={variant.name} assortment={assortment} busy={busy} update={(included, available) => runMutation(
              () => catalogMutation(`/api/v1/brands/${brandId}/branches/${branchId}/catalog/assortment`, "PUT", { variant_id: variant.id, included, available, position: variant.position }, assortment ? { version: assortment.lock_version } : {}),
              `Đã cập nhật assortment cho ${variant.name}.`
            )} />
          })}
        </section>
      </div>
      {menu && <MenuPreview menu={menu} />}
    </div>
  )
}

function AssortmentRow({ variantName, assortment, busy, update }: { variantName: string; assortment: BranchAssortmentRecord | undefined; busy: boolean; update: (included: boolean, available: boolean) => Promise<void> }) {
  const included = assortment?.included ?? false
  const available = assortment?.available ?? false
  return (
    <Card size="sm" role="group" aria-label={`Assortment ${variantName}`}><CardContent className="flex flex-wrap items-center justify-between gap-3">
      <div><p className="font-medium">{variantName}</p><p className="text-xs text-muted-foreground">{included ? (available ? "Included · available" : "Included · unavailable") : "Not included"}</p></div>
      <div className="flex items-center gap-3">
        <label className="flex items-center gap-2 text-sm"><Checkbox checked={included} disabled={busy} onCheckedChange={(checked) => void update(checked === true, checked === true ? available : false)} />Included</label>
        <label className="flex items-center gap-2 text-sm"><Checkbox checked={available} disabled={busy || !included} onCheckedChange={(checked) => void update(true, checked === true)} />Available</label>
      </div>
    </CardContent></Card>
  )
}

function MenuPreview({ menu }: { menu: BranchCommercialMenu }) {
  return (
    <section className="space-y-3" aria-label="Branch menu preview">
      <div><h2 className="text-section font-semibold">Authoritative preview</h2><p className="text-sm text-muted-foreground">Sellability và Price đến trực tiếp từ server quote contract.</p></div>
      <div className="grid gap-3 md:grid-cols-2 xl:grid-cols-3">
        {menu.items.map((item) => (
          <Card key={item.variant_id} size="sm"><CardHeader><div className="flex justify-between gap-2"><div><CardTitle>{item.product.name}</CardTitle><CardDescription>{item.variant_name} · {item.category.name}</CardDescription></div><Badge variant={item.sellable ? "default" : "secondary"}>{item.sellable ? "Sellable" : "Unavailable"}</Badge></div></CardHeader><CardContent>
            {item.price ? <p className="numeric-data text-lg font-bold">{new Intl.NumberFormat("vi-VN").format(item.price.amount_minor)} ₫</p> : <p className="font-medium text-destructive">Chưa có giá published hiệu lực</p>}
            {item.rejection_reasons.length > 0 && <p className="mt-2 text-xs text-muted-foreground">{item.rejection_reasons.join(" · ")}</p>}
          </CardContent></Card>
        ))}
      </div>
    </section>
  )
}

function TextField({ name, label, type = "text", defaultValue }: { name: string; label: string; type?: string; defaultValue?: string }) {
  const id = useId()
  return <div className="space-y-1.5"><Label htmlFor={id}>{label}</Label><Input id={id} name={name} type={type} defaultValue={defaultValue} required /></div>
}

function SelectField({ label, value, onChange, options }: { label: string; value: string; onChange: (value: string) => void; options: Array<{ value: string; label: string }> }) {
  const id = useId()
  return <div className="space-y-1.5"><Label htmlFor={id}>{label}</Label><Select value={value} onValueChange={onChange}><SelectTrigger id={id} className="w-full"><SelectValue placeholder={`Chọn ${label}`} /></SelectTrigger><SelectContent>{options.map((option) => <SelectItem key={option.value} value={option.value}>{option.label}</SelectItem>)}</SelectContent></Select></div>
}

export { CatalogAdminPage }
