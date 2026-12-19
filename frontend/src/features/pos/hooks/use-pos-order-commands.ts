import { useCallback } from "react"
import { messages } from "@after-four/contracts"

import { quoteVariant } from "@/features/catalog/catalog-api"
import {
  addOrderItem,
  changeItemQuantity,
  changeTableReference,
  confirmOrder,
  createDraft,
  removeOrderItem,
  repriceOrder,
} from "@/features/pos/order-api"
import { confirmCash } from "@/features/pos/payment-api"

import type { CommercialMenuItem } from "@/features/catalog/types/catalog"
import type { CommandIntentOptions } from "@/features/pos/hooks/use-command-intent"
import type { OrderMutationOptions } from "@/features/pos/hooks/use-order-mutation-queue"
import type { OrderOperation, Settlement } from "@/features/pos/types/operations"

type OrderMutationRunner = (options: OrderMutationOptions) => Promise<OrderOperation>
type CommandRunner = <T>(
  slot: string,
  fingerprint: string,
  operation: (key: string) => Promise<T>,
  options?: CommandIntentOptions,
) => Promise<T>

type PosOrderCommandsInput = Readonly<{
  branch: Readonly<{ id: string; name: string }> | null
  channel: string
  tableReference: string
  order: OrderOperation | null
  selected: CommercialMenuItem | null
  selections: Record<string, string[]>
  note: string
  runOrderMutation: OrderMutationRunner
  runCommand: CommandRunner
  onDraftCreated: (order: OrderOperation) => void
  onItemAdded: () => void
  onSettlement: (settlement: Settlement) => void
}>

function usePosOrderCommands({
  branch,
  channel,
  tableReference,
  order,
  selected,
  selections,
  note,
  runOrderMutation,
  runCommand,
  onDraftCreated,
  onItemAdded,
  onSettlement,
}: PosOrderCommandsInput) {
  const createDraftCommand = useCallback(() => {
    if (!branch) return Promise.reject(new Error("Không có chi nhánh được cấp quyền."))

    return runOrderMutation({
      slot: "create",
      orderId: null,
      fingerprint: `${branch.id}:${channel}:${tableReference.trim()}`,
      commandLabel: "Tạo đơn nháp",
      resourceReference: branch.name,
      reconciliation: { operation: "order.create", target: { kind: "branch", branch_id: branch.id } },
      operation: ({ branchId, idempotencyKey }) => createDraft(
        branchId,
        channel,
        tableReference.trim() || null,
        { idempotencyKey },
      ),
    }).then(onDraftCreated)
  }, [branch, channel, onDraftCreated, runOrderMutation, tableReference])

  const addItemCommand = useCallback(() => {
    if (!order || !selected) return Promise.reject(new Error(messages.pos.errors.order_not_found))

    return runOrderMutation({
      slot: `add:${selected.variant_id}`,
      orderId: order.id,
      fingerprint: JSON.stringify({ order: order.id, variant: selected.variant_id, selections, note }),
      commandLabel: "Thêm món vào đơn",
      resourceReference: order.orderNumber,
      reconciliation: { operation: "order.item.add", target: { kind: "order", order_id: order.id } },
      operation: async ({ branchId, order: currentOrder, idempotencyKey }) => {
        if (!currentOrder) throw new Error(messages.pos.errors.order_not_found)
        const quoted = await quoteVariant(branchId, selected.variant_id, selections)
        if (!quoted.accepted || !quoted.selections_valid) {
          throw new Error(quoted.selection_reasons.join(" · ") || messages.pos.errors.quote_rejected)
        }
        return addOrderItem(branchId, currentOrder, {
          variantId: selected.variant_id,
          selections,
          quantity: 1,
          note: note.trim() || null,
        }, { idempotencyKey })
      },
    }).then(() => onItemAdded())
  }, [note, onItemAdded, order, runOrderMutation, selected, selections])

  const changeTableReferenceCommand = useCallback((next: string | null, reason: string | null) => {
    if (!order) return Promise.resolve()
    return runOrderMutation({
      slot: "table-reference",
      orderId: order.id,
      fingerprint: `${order.id}:${order.version}:${next}:${reason}`,
      commandLabel: "Cập nhật bàn",
      resourceReference: order.orderNumber,
      reconciliation: { operation: "order.table_reference.change", target: { kind: "order", order_id: order.id } },
      operation: ({ branchId, order: currentOrder, idempotencyKey }) => {
        if (!currentOrder) throw new Error(messages.pos.errors.order_not_found)
        return changeTableReference(branchId, currentOrder, next, reason, { idempotencyKey })
      },
    })
  }, [order, runOrderMutation])

  const changeQuantityCommand = useCallback((itemId: string, quantity: number) => {
    if (!order) return Promise.resolve()
    return runOrderMutation({
      slot: `quantity:${itemId}`,
      orderId: order.id,
      fingerprint: `${order.id}:${itemId}:${quantity}`,
      commandLabel: "Cập nhật số lượng món",
      resourceReference: order.orderNumber,
      reconciliation: { operation: "order.item.quantity.change", target: { kind: "order_item", order_id: order.id, item_id: itemId } },
      operation: ({ branchId, order: currentOrder, idempotencyKey }) => {
        if (!currentOrder) throw new Error(messages.pos.errors.order_not_found)
        return changeItemQuantity(branchId, currentOrder, itemId, quantity, { idempotencyKey })
      },
    })
  }, [order, runOrderMutation])

  const removeItemCommand = useCallback((itemId: string) => {
    if (!order) return Promise.resolve()
    return runOrderMutation({
      slot: `remove:${itemId}`,
      orderId: order.id,
      fingerprint: `${order.id}:${itemId}`,
      commandLabel: "Xóa món khỏi đơn",
      resourceReference: order.orderNumber,
      reconciliation: { operation: "order.item.remove", target: { kind: "order_item", order_id: order.id, item_id: itemId } },
      operation: ({ branchId, order: currentOrder, idempotencyKey }) => {
        if (!currentOrder) throw new Error(messages.pos.errors.order_not_found)
        return removeOrderItem(branchId, currentOrder, itemId, { idempotencyKey })
      },
    })
  }, [order, runOrderMutation])

  const repriceCommand = useCallback(() => {
    if (!order) return Promise.resolve()
    return runOrderMutation({
      slot: "reprice",
      orderId: order.id,
      fingerprint: `${order.id}:${order.version}`,
      commandLabel: "Tính lại giá đơn",
      resourceReference: order.orderNumber,
      reconciliation: { operation: "order.reprice", target: { kind: "order", order_id: order.id } },
      operation: ({ branchId, order: currentOrder, idempotencyKey }) => {
        if (!currentOrder) throw new Error(messages.pos.errors.order_not_found)
        return repriceOrder(branchId, currentOrder, { idempotencyKey })
      },
    })
  }, [order, runOrderMutation])

  const confirmOrderCommand = useCallback(() => {
    if (!order) return Promise.resolve()
    return runOrderMutation({
      slot: "confirm",
      orderId: order.id,
      fingerprint: `${order.id}:${order.version}`,
      commandLabel: "Xác nhận đơn",
      resourceReference: order.orderNumber,
      reconciliation: { operation: "order.confirm", target: { kind: "order", order_id: order.id } },
      operation: ({ branchId, order: currentOrder, idempotencyKey }) => {
        if (!currentOrder) throw new Error(messages.pos.errors.order_not_found)
        return confirmOrder(branchId, currentOrder, { idempotencyKey })
      },
    })
  }, [order, runOrderMutation])

  const confirmCashCommand = useCallback(() => {
    if (!branch || !order) return Promise.resolve()
    return runCommand(
      "cash",
      order.id,
      (key) => confirmCash(branch.id, order.id, { idempotencyKey: key }),
      commandEvidence(
        "Xác nhận thanh toán tiền mặt",
        order.orderNumber,
        "payment.cash.confirm",
        { kind: "order", order_id: order.id },
      ),
    ).then(onSettlement)
  }, [branch, onSettlement, order, runCommand])

  return {
    addItemCommand,
    changeQuantityCommand,
    changeTableReferenceCommand,
    confirmCashCommand,
    confirmOrderCommand,
    createDraftCommand,
    removeItemCommand,
    repriceCommand,
  }
}

function commandEvidence(
  commandLabel: string,
  resourceReference: string,
  operation: string,
  target: Record<string, string>,
) {
  return { commandLabel, resourceReference, reconciliation: { operation, target } }
}

export { usePosOrderCommands }
export type { PosOrderCommandsInput }
