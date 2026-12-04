import { Plus } from "lucide-react"
import { useState } from "react"

import { Button } from "@/components/ui/button"
import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card"
import {
  EditNameForm,
  EntityCard,
  LifecycleActions,
  SelectField,
  TextField,
} from "@/features/catalog/components/catalog-administration-controls"
import { catalogMutation } from "@/features/catalog/catalog-api"

import type { RunMutation } from "@/features/catalog/components/catalog-administration-controls"
import type { CatalogAdministrationSnapshot } from "@/features/catalog/types/catalog"
import type { ReactNode } from "react"

function CatalogMasterDataPanel({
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
                () => catalogMutation(
                  `/api/v1/brands/${brandId}/catalog/categories/${category.id}`,
                  "PATCH",
                  { name },
                  { version: category.lock_version }
                ),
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
                () => catalogMutation(
                  `/api/v1/brands/${brandId}/catalog/products/${product.id}`,
                  "PATCH",
                  { name },
                  { version: product.lock_version }
                ),
                `Đã cập nhật Product ${product.code}.`
              )}
            />
            <p className="text-xs text-muted-foreground">
              Lifecycle bị khóa bởi ODB-CAT-39; không có nút giả lập.
            </p>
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
                () => catalogMutation(
                  `/api/v1/brands/${brandId}/catalog/variants/${variant.id}`,
                  "PATCH",
                  { name },
                  { version: variant.lock_version }
                ),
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

function EntityColumn({
  title,
  description,
  children,
}: {
  title: string
  description: string
  children: ReactNode
}) {
  return (
    <section className="space-y-3" aria-label={title}>
      <div><h2 className="text-section font-semibold">{title}</h2><p className="text-sm text-muted-foreground">{description}</p></div>
      {children}
    </section>
  )
}

function CreateCategoryForm({
  brandId,
  busy,
  runMutation,
}: {
  brandId: string
  busy: boolean
  runMutation: RunMutation
}) {
  return (
    <SimpleCreateForm
      title="Tạo Category"
      fields={["code", "name"]}
      busy={busy}
      onSubmit={(data) => runMutation(
        () => catalogMutation(`/api/v1/brands/${brandId}/catalog/categories`, "POST", data),
        "Đã tạo Category ở trạng thái Draft."
      )}
    />
  )
}

function CreateProductForm({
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
  const [categoryId, setCategoryId] = useState("")
  return (
    <Card size="sm"><CardHeader><CardTitle>Tạo Product</CardTitle></CardHeader><CardContent>
      <form className="space-y-3" onSubmit={(event) => {
        event.preventDefault()
        const form = new FormData(event.currentTarget)
        void runMutation(
          () => catalogMutation(`/api/v1/brands/${brandId}/catalog/products`, "POST", {
            category_id: categoryId,
            code: form.get("code"),
            name: form.get("name"),
          }),
          "Đã tạo Product ở trạng thái Draft."
        )
      }}>
        <SelectField
          label="Category"
          value={categoryId}
          onChange={setCategoryId}
          options={snapshot.categories.map((item) => ({ value: item.id, label: item.name }))}
        />
        <TextField name="code" label="Code" /><TextField name="name" label="Tên" />
        <Button disabled={busy || !categoryId}><Plus aria-hidden="true" />Tạo Product</Button>
      </form>
    </CardContent></Card>
  )
}

function CreateVariantForm({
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
  const [productId, setProductId] = useState("")
  return (
    <Card size="sm"><CardHeader><CardTitle>Tạo Variant</CardTitle></CardHeader><CardContent>
      <form className="space-y-3" onSubmit={(event) => {
        event.preventDefault()
        const form = new FormData(event.currentTarget)
        void runMutation(
          () => catalogMutation(`/api/v1/brands/${brandId}/catalog/variants`, "POST", {
            product_id: productId,
            code: form.get("code"),
            name: form.get("name"),
            customer_visible: false,
          }),
          "Đã tạo Variant ở trạng thái Draft."
        )
      }}>
        <SelectField
          label="Product"
          value={productId}
          onChange={setProductId}
          options={snapshot.products.map((item) => ({ value: item.id, label: item.name }))}
        />
        <TextField name="code" label="Code" /><TextField name="name" label="Tên" />
        <Button disabled={busy || !productId}><Plus aria-hidden="true" />Tạo Variant</Button>
      </form>
    </CardContent></Card>
  )
}

function SimpleCreateForm({
  title,
  fields,
  busy,
  onSubmit,
}: {
  title: string
  fields: string[]
  busy: boolean
  onSubmit: (data: Record<string, unknown>) => Promise<void>
}) {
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

export { CatalogMasterDataPanel }
