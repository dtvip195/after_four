import { useCallback, useMemo } from "react"

import { catalogMutation, type CatalogRequest } from "@/features/catalog/catalog-api"
import { catalogLifecycleActionLabel } from "@/features/catalog/catalog-labels"

import type { CatalogProductDraftInput } from "@/features/catalog/types/catalog"

type RunMutation = (action: () => Promise<unknown>, message: string) => Promise<unknown>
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
  request,
}: {
  brandId: string
  branchId: string
  runMutation: RunMutation
  request?: CatalogRequest
}) {
  const mutate = useCallback(
    async (
      path: string,
      method: "POST" | "PATCH" | "PUT",
      body: Record<string, unknown> | undefined,
      options: VersionOptions,
      message: string
    ) => { await runMutation(() => catalogMutation(path, method, body, options, request), message) },
    [request, runMutation]
  )

  return useMemo(() => ({
    createCategory: (attributes: Record<string, unknown>) => mutate(
      `/api/v1/brands/${brandId}/catalog/categories`,
      "POST",
      attributes,
      {},
      "Đã tạo danh mục ở trạng thái nháp."
    ),
    updateCategory: (id: string, name: string, version: number, code: string) => mutate(
      `/api/v1/brands/${brandId}/catalog/categories/${id}`,
      "PATCH",
      { name },
      { version },
      `Đã cập nhật danh mục ${code}.`
    ),
    createProduct: (categoryId: string, code: FormDataEntryValue | null, name: FormDataEntryValue | null) => mutate(
      `/api/v1/brands/${brandId}/catalog/products`,
      "POST",
      { category_id: categoryId, code, name },
      {},
      "Đã tạo sản phẩm ở trạng thái nháp."
    ),
    updateProduct: (id: string, name: string, version: number, code: string) => mutate(
      `/api/v1/brands/${brandId}/catalog/products/${id}`,
      "PATCH",
      { name },
      { version },
      `Đã cập nhật sản phẩm ${code}.`
    ),
    createProductDraft: (input: CatalogProductDraftInput) => runMutation(async () => {
      const product = await catalogMutation(
        `/api/v1/brands/${brandId}/catalog/products`,
        "POST",
        {
          category_id: input.categoryId,
          code: input.productCode,
          name: input.productName,
          description: input.description || undefined,
        },
        {},
        request,
      )
      const productId = product.data.id
      const variant = await catalogMutation(
        `/api/v1/brands/${brandId}/catalog/variants`,
        "POST",
        {
          product_id: productId,
          code: input.variantCode,
          name: input.variantName,
          customer_visible: true,
        },
        {},
        request,
      )
      const variantId = variant.data.id
      await catalogMutation(
        `/api/v1/brands/${brandId}/branches/${branchId}/catalog/price-versions`,
        "POST",
        {
          variant_id: variantId,
          amount_minor: input.amountMinor,
          effective_from: new Date().toISOString(),
        },
        { idempotencyKey: crypto.randomUUID() },
        request,
      )
      if (input.included) {
        await catalogMutation(
          `/api/v1/brands/${brandId}/branches/${branchId}/catalog/assortment`,
          "PUT",
          { variant_id: variantId, included: true, available: input.available, position: 0 },
          {},
          request,
        )
      }
      await Promise.all(input.modifierGroupIds.map((modifierGroupId, position) => catalogMutation(
        `/api/v1/brands/${brandId}/catalog/modifier-applications`,
        "PUT",
        { modifier_group_id: modifierGroupId, product_id: productId, variant_id: variantId, enabled: true, position },
        {},
        request,
      )))
    }, "Đã tạo món, giá nháp và phạm vi chi nhánh. Món vẫn ở trạng thái nháp."),
    updateProductDraft: (input: CatalogProductDraftInput) => runMutation(async () => {
      if (!input.productId || input.productVersion === undefined || !input.variantId || input.variantVersion === undefined) return
      await catalogMutation(
        `/api/v1/brands/${brandId}/catalog/products/${input.productId}`,
        "PATCH",
        { name: input.productName, description: input.description || undefined },
        { version: input.productVersion },
        request,
      )
      await catalogMutation(
        `/api/v1/brands/${brandId}/catalog/variants/${input.variantId}`,
        "PATCH",
        { name: input.variantName, customer_visible: true },
        { version: input.variantVersion },
        request,
      )
      if (input.priceVersionId && input.priceVersion !== undefined) {
        await catalogMutation(
          `/api/v1/brands/${brandId}/branches/${branchId}/catalog/price-versions/${input.priceVersionId}`,
          "PATCH",
          { amount_minor: input.amountMinor },
          { version: input.priceVersion },
          request,
        )
      }
      if (input.variantId && (input.assortmentDirty || input.assortmentVersion === undefined)) {
        await catalogMutation(
          `/api/v1/brands/${brandId}/branches/${branchId}/catalog/assortment`,
          "PUT",
          { variant_id: input.variantId, included: input.included, available: input.included && input.available, position: 0 },
          input.assortmentVersion === undefined ? {} : { version: input.assortmentVersion },
          request,
        )
      }
      await Promise.all(input.modifierGroupIds.map((modifierGroupId, position) => catalogMutation(
        `/api/v1/brands/${brandId}/catalog/modifier-applications`,
        "PUT",
        { modifier_group_id: modifierGroupId, product_id: input.productId, variant_id: input.variantId, enabled: true, position },
        {},
        request,
      )))
    }, "Đã cập nhật thông tin món. Món vẫn ở trạng thái nháp."),
    createModifierDraft: (input: { groupCode: string; groupName: string; optionCode: string; optionName: string }) => runMutation(async () => {
      const group = await catalogMutation(
        `/api/v1/brands/${brandId}/catalog/modifier-groups`,
        "POST",
        { code: input.groupCode, name: input.groupName, minimum_selections: 0, maximum_selections: 1, position: 0 },
        {},
        request,
      )
      await catalogMutation(
        `/api/v1/brands/${brandId}/catalog/modifier-options`,
        "POST",
        { modifier_group_id: group.data.id, code: input.optionCode, name: input.optionName, position: 0 },
        {},
        request,
      )
    }, "Đã tạo topping / phụ thêm ở trạng thái nháp."),
    createVariant: (productId: string, code: FormDataEntryValue | null, name: FormDataEntryValue | null) => mutate(
      `/api/v1/brands/${brandId}/catalog/variants`,
      "POST",
      { product_id: productId, code, name, customer_visible: false },
      {},
      "Đã tạo biến thể ở trạng thái nháp."
    ),
    updateVariant: (id: string, name: string, version: number, code: string) => mutate(
      `/api/v1/brands/${brandId}/catalog/variants/${id}`,
      "PATCH",
      { name },
      { version },
      `Đã cập nhật biến thể ${code}.`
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
      `Đã chuyển sang trạng thái ${catalogLifecycleActionLabel(action).toLocaleLowerCase("vi-VN")}.`
    ),
    createModifierGroup: (attributes: Record<string, unknown>) => mutate(
      `/api/v1/brands/${brandId}/catalog/modifier-groups`,
      "POST",
      attributes,
      {},
      "Đã tạo nhóm tùy chọn ở trạng thái nháp."
    ),
    createModifierOption: (attributes: Record<string, unknown>) => mutate(
      `/api/v1/brands/${brandId}/catalog/modifier-options`,
      "POST",
      attributes,
      {},
      "Đã tạo lựa chọn ở trạng thái nháp."
    ),
    upsertModifierApplication: (attributes: Record<string, unknown>) => mutate(
      `/api/v1/brands/${brandId}/catalog/modifier-applications`,
      "PUT",
      attributes,
      {},
      "Đã cập nhật phạm vi tùy chọn."
    ),
    updateModifierGroup: (id: string, name: string, version: number, code: string) => mutate(
      `/api/v1/brands/${brandId}/catalog/modifier-groups/${id}`,
      "PATCH",
      { name },
      { version },
      `Đã cập nhật nhóm tùy chọn ${code}.`
    ),
    updateModifierOption: (id: string, name: string, version: number, code: string) => mutate(
      `/api/v1/brands/${brandId}/catalog/modifier-options/${id}`,
      "PATCH",
      { name },
      { version },
      `Đã cập nhật lựa chọn ${code}.`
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
      "Đã tạo giá nháp; giá chưa được bán."
    ),
    submitPrice: (id: string, version: number) => mutate(
      `/api/v1/brands/${brandId}/branches/${branchId}/catalog/price-versions/${id}/submissions`,
      "POST",
      undefined,
      { version },
      "Đã gửi giá để duyệt; vẫn chưa phải giá bán."
    ),
    cancelPrice: (id: string, reason: string, version: number) => mutate(
      `/api/v1/brands/${brandId}/branches/${branchId}/catalog/price-versions/${id}/cancellations`,
      "POST",
      { reason },
      { version },
      "Đã hủy giá chưa công bố và giữ nguyên lịch sử."
    ),
    publishMenu: (version?: number) => mutate(
      `/api/v1/brands/${brandId}/branches/${branchId}/catalog/menu-publications`,
      "POST",
      undefined,
      version === undefined ? {} : { version },
      "Đã công bố thực đơn Chi nhánh sau khi máy chủ xác minh đầy đủ."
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
      `Đã cập nhật danh sách hàng cho ${variantName}.`
    ),
  }), [brandId, branchId, mutate, request, runMutation])
}

export { useCatalogAdministrationMutations }
export type CatalogAdministrationMutations = ReturnType<typeof useCatalogAdministrationMutations>
