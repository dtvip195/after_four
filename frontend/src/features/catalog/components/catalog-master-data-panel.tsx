import { Plus } from "lucide-react"
import { useState } from "react"

import { Button } from "@/components/ui/button"
import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card"
import {
  CatalogForm,
  EditNameForm,
  EntityCard,
  LifecycleActions,
  SelectField,
  TextField,
} from "@/features/catalog/components/catalog-administration-controls"

import type { CatalogAdministrationMutations } from "@/features/catalog/hooks/use-catalog-administration-mutations"
import type { CatalogAdministrationSnapshot } from "@/features/catalog/types/catalog"
import type { ReactNode } from "react"

function CatalogMasterDataPanel({
  snapshot,
  busy,
  mutations,
}: {
  snapshot: CatalogAdministrationSnapshot
  busy: boolean
  mutations: CatalogAdministrationMutations
}) {
  return (
    <div className="grid gap-5 xl:grid-cols-3">
      <EntityColumn title="Danh mục" description="Tổ chức cấp cao của thực đơn.">
        <CreateCategoryForm busy={busy} mutations={mutations} />
        {snapshot.categories.map((category) => (
          <EntityCard key={category.id} title={category.name} code={category.code} status={category.lifecycle_status}>
            <EditNameForm
              value={category.name}
              busy={busy}
              onSave={(name) => mutations.updateCategory(
                category.id,
                name,
                category.lock_version,
                category.code
              )}
            />
            <LifecycleActions
              type="categories"
              recordId={category.id}
              status={category.lifecycle_status}
              version={category.lock_version}
              busy={busy}
              onTransition={mutations.transition}
            />
          </EntityCard>
        ))}
      </EntityColumn>

      <EntityColumn title="Sản phẩm" description="Vòng đời sản phẩm đang chờ chính sách của Chủ sở hữu.">
        <CreateProductForm snapshot={snapshot} busy={busy} mutations={mutations} />
        {snapshot.products.map((product) => (
          <EntityCard key={product.id} title={product.name} code={product.code} status={product.lifecycle_status}>
            <EditNameForm
              value={product.name}
              busy={busy}
              onSave={(name) => mutations.updateProduct(
                product.id,
                name,
                product.lock_version,
                product.code
              )}
            />
            <p className="text-xs text-muted-foreground">
              Vòng đời sản phẩm đang chờ chính sách của Chủ sở hữu; hệ thống không hiển thị thao tác giả.
            </p>
          </EntityCard>
        ))}
      </EntityColumn>

      <EntityColumn title="Biến thể" description="Đơn vị có thể bán và được gắn giá.">
        <CreateVariantForm snapshot={snapshot} busy={busy} mutations={mutations} />
        {snapshot.variants.map((variant) => (
          <EntityCard key={variant.id} title={variant.name} code={variant.code} status={variant.lifecycle_status}>
            <EditNameForm
              value={variant.name}
              busy={busy}
              onSave={(name) => mutations.updateVariant(
                variant.id,
                name,
                variant.lock_version,
                variant.code
              )}
            />
            <LifecycleActions
              type="variants"
              recordId={variant.id}
              status={variant.lifecycle_status}
              version={variant.lock_version}
              busy={busy}
              onTransition={mutations.transition}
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
  busy,
  mutations,
}: {
  busy: boolean
  mutations: CatalogAdministrationMutations
}) {
  return (
    <SimpleCreateForm
      title="Tạo danh mục"
      fields={["code", "name"]}
      busy={busy}
      onSubmit={mutations.createCategory}
    />
  )
}

function CreateProductForm({
  snapshot,
  busy,
  mutations,
}: {
  snapshot: CatalogAdministrationSnapshot
  busy: boolean
  mutations: CatalogAdministrationMutations
}) {
  const [categoryId, setCategoryId] = useState("")
  return (
    <Card size="sm"><CardHeader><CardTitle>Tạo sản phẩm</CardTitle></CardHeader><CardContent>
      <CatalogForm className="space-y-3" onSubmit={(form) => {
        void mutations.createProduct(categoryId, form.get("code"), form.get("name"))
      }}>
        <SelectField
          label="Danh mục"
          value={categoryId}
          onChange={setCategoryId}
          options={snapshot.categories.map((item) => ({ value: item.id, label: item.name }))}
        />
        <TextField name="code" label="Mã" /><TextField name="name" label="Tên" />
        <Button disabled={busy || !categoryId}><Plus aria-hidden="true" />Tạo sản phẩm</Button>
      </CatalogForm>
    </CardContent></Card>
  )
}

function CreateVariantForm({
  snapshot,
  busy,
  mutations,
}: {
  snapshot: CatalogAdministrationSnapshot
  busy: boolean
  mutations: CatalogAdministrationMutations
}) {
  const [productId, setProductId] = useState("")
  return (
    <Card size="sm"><CardHeader><CardTitle>Tạo biến thể</CardTitle></CardHeader><CardContent>
      <CatalogForm className="space-y-3" onSubmit={(form) => {
        void mutations.createVariant(productId, form.get("code"), form.get("name"))
      }}>
        <SelectField
          label="Sản phẩm"
          value={productId}
          onChange={setProductId}
          options={snapshot.products.map((item) => ({ value: item.id, label: item.name }))}
        />
        <TextField name="code" label="Mã" /><TextField name="name" label="Tên" />
        <Button disabled={busy || !productId}><Plus aria-hidden="true" />Tạo biến thể</Button>
      </CatalogForm>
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
      <CatalogForm className="space-y-3" onSubmit={(form) => {
        void onSubmit(Object.fromEntries(fields.map((field) => [field, form.get(field)])))
      }}>
        {fields.map((field) => <TextField key={field} name={field} label={field === "code" ? "Mã" : "Tên"} />)}
        <Button disabled={busy}><Plus aria-hidden="true" />Tạo</Button>
      </CatalogForm>
    </CardContent></Card>
  )
}

export { CatalogMasterDataPanel }
