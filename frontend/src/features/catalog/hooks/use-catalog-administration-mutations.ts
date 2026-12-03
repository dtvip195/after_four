import { useCallback, useMemo } from "react"

import { catalogMutation } from "@/features/catalog/catalog-api"

type RunMutation = (action: () => Promise<unknown>, message: string) => Promise<void>
type LifecycleType = "categories" | "variants" | "modifier-groups" | "modifier-options"
type VersionOptions = { version?: number; idempotencyKey?: string }

function utcDatetimeLocalToIso(value: string) {
  const utcWallTime = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}$/.test(value)
    ? `${value}:00.000Z`
    : `${value}Z`
  return new Date(utcWallTime).toISOString()
}

function useCatalogAdministrationMutations({
  brandId,
  branchId,
  runMutation,
}: {
  brandId: string
  branchId: string
  runMutation: RunMutation
}) {
  const mutate = useCallback(
    (
      path: string,
      method: "POST" | "PATCH" | "PUT",
      body: Record<string, unknown> | undefined,
      options: VersionOptions,
      message: string
    ) => runMutation(() => catalogMutation(path, method, body, options), message),
    [runMutation]
  )

  return useMemo(() => ({
    createCategory: (attributes: Record<string, unknown>) => mutate(
      `/api/v1/brands/${brandId}/catalog/categories`,
      "POST",
      attributes,
      {},
      "Đã tạo Category ở trạng thái Draft."
    ),
    updateCategory: (id: string, name: string, version: number, code: string) => mutate(
      `/api/v1/brands/${brandId}/catalog/categories/${id}`,
      "PATCH",
      { name },
      { version },
      `Đã cập nhật Category ${code}.`
    ),
    createProduct: (categoryId: string, code: FormDataEntryValue | null, name: FormDataEntryValue | null) => mutate(
      `/api/v1/brands/${brandId}/catalog/products`,
      "POST",
      { category_id: categoryId, code, name },
      {},
      "Đã tạo Product ở trạng thái Draft."
    ),
    updateProduct: (id: string, name: string, version: number, code: string) => mutate(
      `/api/v1/brands/${brandId}/catalog/products/${id}`,
      "PATCH",
      { name },
      { version },
      `Đã cập nhật Product ${code}.`
    ),
    createVariant: (productId: string, code: FormDataEntryValue | null, name: FormDataEntryValue | null) => mutate(
      `/api/v1/brands/${brandId}/catalog/variants`,
      "POST",
      { product_id: productId, code, name, customer_visible: false },
      {},
      "Đã tạo Variant ở trạng thái Draft."
    ),
    updateVariant: (id: string, name: string, version: number, code: string) => mutate(
      `/api/v1/brands/${brandId}/catalog/variants/${id}`,
      "PATCH",
      { name },
      { version },
      `Đã cập nhật Variant ${code}.`
    ),
    transition: (
      type: LifecycleType,
      recordId: string,
      action: string,
      reason: string | undefined,
      version: number
    ) => mutate(
      `/api/v1/brands/${brandId}/catalog/${type}/${recordId}/transitions`,
      "POST",
      { action, reason },
      { version },
      `Đã áp dụng chuyển trạng thái ${action}.`
    ),
    createModifierGroup: (attributes: Record<string, unknown>) => mutate(
      `/api/v1/brands/${brandId}/catalog/modifier-groups`,
      "POST",
      attributes,
      {},
      "Đã tạo Modifier Group ở trạng thái Draft."
    ),
    createModifierOption: (attributes: Record<string, unknown>) => mutate(
      `/api/v1/brands/${brandId}/catalog/modifier-options`,
      "POST",
      attributes,
      {},
      "Đã tạo Modifier Option ở trạng thái Draft."
    ),
    upsertModifierApplication: (attributes: Record<string, unknown>) => mutate(
      `/api/v1/brands/${brandId}/catalog/modifier-applications`,
      "PUT",
      attributes,
      {},
      "Đã cập nhật phạm vi Modifier."
    ),
    updateModifierGroup: (id: string, name: string, version: number, code: string) => mutate(
      `/api/v1/brands/${brandId}/catalog/modifier-groups/${id}`,
      "PATCH",
      { name },
      { version },
      `Đã cập nhật Modifier Group ${code}.`
    ),
    updateModifierOption: (id: string, name: string, version: number, code: string) => mutate(
      `/api/v1/brands/${brandId}/catalog/modifier-options/${id}`,
      "PATCH",
      { name },
      { version },
      `Đã cập nhật Modifier Option ${code}.`
    ),
    createPrice: (variantId: string, amountMinor: string, effectiveFrom: string) => mutate(
      `/api/v1/brands/${brandId}/branches/${branchId}/catalog/price-versions`,
      "POST",
      {
        variant_id: variantId,
        amount_minor: amountMinor,
        effective_from: utcDatetimeLocalToIso(effectiveFrom),
      },
      { idempotencyKey: crypto.randomUUID() },
      "Đã tạo Draft Price; giá chưa được bán."
    ),
    submitPrice: (id: string, version: number) => mutate(
      `/api/v1/brands/${brandId}/branches/${branchId}/catalog/price-versions/${id}/submissions`,
      "POST",
      undefined,
      { version },
      "Đã submit Price; vẫn chưa phải giá bán."
    ),
    cancelPrice: (id: string, reason: string, version: number) => mutate(
      `/api/v1/brands/${brandId}/branches/${branchId}/catalog/price-versions/${id}/cancellations`,
      "POST",
      { reason },
      { version },
      "Đã cancel Price chưa publish và giữ nguyên lịch sử."
    ),
    publishMenu: (version?: number) => mutate(
      `/api/v1/brands/${brandId}/branches/${branchId}/catalog/menu-publications`,
      "POST",
      undefined,
      version === undefined ? {} : { version },
      "Đã publish Branch menu sau khi máy chủ xác minh đầy đủ."
    ),
    upsertAssortment: ({
      variantId,
      included,
      available,
      position,
      version,
      variantName,
    }: {
      variantId: string
      included: boolean
      available: boolean
      position: number
      version?: number
      variantName: string
    }) => mutate(
      `/api/v1/brands/${brandId}/branches/${branchId}/catalog/assortment`,
      "PUT",
      { variant_id: variantId, included, available, position },
      version === undefined ? {} : { version },
      `Đã cập nhật assortment cho ${variantName}.`
    ),
  }), [brandId, branchId, mutate])
}

export { useCatalogAdministrationMutations }
export type CatalogAdministrationMutations = ReturnType<typeof useCatalogAdministrationMutations>
