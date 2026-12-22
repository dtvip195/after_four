import { useCallback } from "react"
import { messages } from "@after-four/contracts"

import { quoteVariant } from "@/features/catalog/catalog-api"
import {
  addOrderItem,
  changeItemQuantity,
  confirmOrder,
  createDraft,
  removeOrderItem,
  repriceOrder,
} from "@/features/pos/order-api"
import { ApiRepresentationError } from "@/lib/api-client"
import { confirmCash } from "@/features/pos/payment-api"

import type { CommercialMenuItem } from "@/features/catalog/types/catalog"
import type { OrderMutationOptions } from "@/features/pos/hooks/use-order-mutation-queue"
import type { OrderOperation, Settlement } from "@/features/pos/types/operations"

type OrderMutationRunner = <T>(options: OrderMutationOptions<T>) => Promise<T>

type PosOrderCommandsInput = Readonly<{
  branch: Readonly<{ id: string; name: string }>
  channel: string
  tableReference?: string | null
  draftKey: string
  runOrderMutation: OrderMutationRunner
}>

function usePosOrderCommands({ branch, channel, tableReference = null, draftKey, runOrderMutation }: PosOrderCommandsInput) {
  const createDraftCommand = useCallback(() => {
    const normalizedTable = channel === "dine_in" ? (tableReference?.trim() || null) : null
    return runOrderMutation({
      slot: "create",
      idempotencyKey: draftKey,
      orderId: null,
      fingerprint: `${branch.id}:${channel}:${normalizedTable ?? ""}`,
      commandLabel: "Tạo đơn nháp",
      resourceReference: branch.name,
      reconciliation: { operation: "order.create", target: { kind: "branch", branch_id: branch.id } },
      operation: ({ branchId, idempotencyKey }) => createDraft(
        branchId,
        channel,
        normalizedTable,
        { idempotencyKey },
      ),
      orderFromResult: (result) => result,
    })
  }, [branch, channel, draftKey, runOrderMutation, tableReference])

  const addItemCommand = useCallback((
    order: OrderOperation, item: CommercialMenuItem, selections: Record<string, string[]>, note: string, quantity = 1,
  ) => {
    return runOrderMutation({
      slot: `add:${item.variant_id}`,
      orderId: order.id,
      fingerprint: (latest) => JSON.stringify([latest?.version, item.variant_id, selections, note, quantity]),
      commandLabel: "Thêm món vào đơn",
      resourceReference: order.orderNumber,
      reconciliation: { operation: "order.item.add", target: { kind: "order", order_id: order.id } },
      operation: async ({ branchId, order: latest, idempotencyKey, assertCurrent }) => {
        if (!latest) throw new Error(messages.pos.errors.order_not_found)
        const quoted = await quoteVariant(branchId, item.variant_id, selections)
        assertCurrent()
        if (!quoted.accepted || !quoted.selections_valid) {
          throw new Error(messages.pos.errors.quote_rejected)
        }
        return addOrderItem(branchId, latest, {
          variantId: item.variant_id,
          selections,
          quantity,
          note: note.trim() || null,
        }, { idempotencyKey })
      },
      orderFromResult: (result) => result,
    })
  }, [runOrderMutation])

  const changeQuantityCommand = useCallback((order: OrderOperation, itemId: string, quantity: number) => {
    return runOrderMutation({
      slot: `quantity:${itemId}`,
      orderId: order.id,
      fingerprint: (latest) => `${latest?.version}:${itemId}:${quantity}`,
      commandLabel: "Cập nhật số lượng món",
      resourceReference: order.orderNumber,
      reconciliation: { operation: "order.item.quantity.change", target: { kind: "order_item", order_id: order.id, item_id: itemId } },
      operation: ({ branchId, order: latest, idempotencyKey }) => {
        if (!latest) throw new Error(messages.pos.errors.order_not_found)
        return changeItemQuantity(branchId, latest, itemId, quantity, { idempotencyKey })
      },
      orderFromResult: (result) => result,
    })
  }, [runOrderMutation])

  const removeItemCommand = useCallback((order: OrderOperation, itemId: string) => {
    return runOrderMutation({
      slot: `remove:${itemId}`,
      orderId: order.id,
      fingerprint: `${order.id}:${itemId}`,
      commandLabel: "Xóa món khỏi đơn",
      resourceReference: order.orderNumber,
      reconciliation: { operation: "order.item.remove", target: { kind: "order_item", order_id: order.id, item_id: itemId } },
      operation: ({ branchId, order: latest, idempotencyKey }) => {
        if (!latest) throw new Error(messages.pos.errors.order_not_found)
        return removeOrderItem(branchId, latest, itemId, { idempotencyKey })
      },
      orderFromResult: (result) => result,
    })
  }, [runOrderMutation])

  const repriceCommand = useCallback((order: OrderOperation) => {
    return runOrderMutation({
      slot: "reprice",
      orderId: order.id,
      fingerprint: (latest) => String(latest?.version),
      commandLabel: "Tính lại giá đơn",
      resourceReference: order.orderNumber,
      reconciliation: { operation: "order.reprice", target: { kind: "order", order_id: order.id } },
      operation: ({ branchId, order: latest, idempotencyKey }) => {
        if (!latest) throw new Error(messages.pos.errors.order_not_found)
        return repriceOrder(branchId, latest, { idempotencyKey })
      },
      orderFromResult: (result) => result,
    })
  }, [runOrderMutation])

  const confirmOrderCommand = useCallback((order: OrderOperation) => {
    return runOrderMutation({
      slot: "confirm",
      orderId: order.id,
      fingerprint: (latest) => String(latest?.version),
      commandLabel: "Xác nhận đơn",
      resourceReference: order.orderNumber,
      reconciliation: { operation: "order.confirm", target: { kind: "order", order_id: order.id } },
      operation: ({ branchId, order: latest, idempotencyKey }) => {
        if (!latest) throw new Error(messages.pos.errors.order_not_found)
        return confirmOrder(branchId, latest, { idempotencyKey })
      },
      orderFromResult: (result) => result,
    })
  }, [runOrderMutation])

  const confirmCashCommand = useCallback((order: OrderOperation): Promise<Settlement> => {
    return runOrderMutation({
      slot: "cash",
      orderId: order.id,
      fingerprint: order.id,
      operation: async ({ branchId, idempotencyKey }) => {
        const settlement = await confirmCash(branchId, order.id, { idempotencyKey })
        if (settlement.orderId !== order.id) throw new ApiRepresentationError()
        return settlement
      },
      commandLabel: "Xác nhận thanh toán tiền mặt",
      resourceReference: order.orderNumber,
      reconciliation: { operation: "payment.cash.confirm", target: { kind: "order", order_id: order.id } },
    })
  }, [runOrderMutation])

  return {
    addItemCommand,
    changeQuantityCommand,
    confirmCashCommand,
    confirmOrderCommand,
    createDraftCommand,
    removeItemCommand,
    repriceCommand,
  }
}

export { usePosOrderCommands }
export type { OrderMutationRunner }
