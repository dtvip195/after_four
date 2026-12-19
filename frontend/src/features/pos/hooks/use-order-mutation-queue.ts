import { useCallback, useEffect, useRef } from "react"

import { ApiError } from "@/lib/api-client"
import { readOrder } from "@/features/pos/order-api"
import { useBranchScope } from "@/features/pos/branch-scope-context"
import { useCommandIntent } from "@/features/pos/hooks/use-command-intent"

import type { OrderOperation } from "@/features/pos/types/operations"
import type { CommandReconciliationDescriptor } from "@/features/pos/lib/command-outcome-store"

type OrderMutationInput = Readonly<{
  branchId: string
  order: OrderOperation | null
  idempotencyKey: string
}>

type OrderMutationOptions = Readonly<{
  slot: string
  orderId: string | null
  fingerprint: string | ((order: OrderOperation | null) => string)
  commandLabel: string
  resourceReference: string | ((order: OrderOperation | null) => string)
  reconciliation: CommandReconciliationDescriptor
  operation: (input: OrderMutationInput) => Promise<OrderOperation>
}>

class StaleQueuedOrderMutationError extends Error {
  constructor() {
    super("Thao tác đơn đã cũ và không được gửi lại.")
    this.name = "StaleQueuedOrderMutationError"
  }
}

function isConcurrentOrderError(error: unknown): error is ApiError {
  return error instanceof ApiError && error.status === 409 && error.code === "concurrent_modification"
}

function useOrderMutationQueue(onOrderChange: (order: OrderOperation | null) => void) {
  const { captureBranchScope, isBranchScopeCurrent } = useBranchScope()
  const { busySlot, clearCommandState, commandError, runCommand, unknownOutcome } = useCommandIntent()
  const currentOrder = useRef<OrderOperation | null>(null)
  const queue = useRef(Promise.resolve())

  const setCurrentOrder = useCallback((order: OrderOperation | null) => {
    currentOrder.current = order
    onOrderChange(order)
  }, [onOrderChange])

  useEffect(() => () => {
    currentOrder.current = null
  }, [])

  const runOrderMutation = useCallback((options: OrderMutationOptions) => {
    const capturedScope = captureBranchScope()
    const task = queue.current.catch(() => undefined).then(async () => {
      if (!capturedScope.branchId || !isBranchScopeCurrent(capturedScope)) {
        throw new StaleQueuedOrderMutationError()
      }
      const order = currentOrder.current
      if (options.orderId !== null && (!order || order.id !== options.orderId)) {
        throw new StaleQueuedOrderMutationError()
      }

      try {
        const result = await runCommand(
          options.slot,
          typeof options.fingerprint === "function" ? options.fingerprint(order) : options.fingerprint,
          (key) => options.operation({ branchId: capturedScope.branchId!, order, idempotencyKey: key }),
          {
            commandLabel: options.commandLabel,
            resourceReference: typeof options.resourceReference === "function"
              ? options.resourceReference(order)
              : options.resourceReference,
            reconciliation: options.reconciliation,
          },
        )
        if (!isBranchScopeCurrent(capturedScope) ||
          (options.orderId !== null && currentOrder.current?.id !== options.orderId)) {
          throw new StaleQueuedOrderMutationError()
        }
        setCurrentOrder(result)
        return result
      } catch (caught: unknown) {
        if (isConcurrentOrderError(caught) && options.orderId && isBranchScopeCurrent(capturedScope)) {
          try {
            const authoritative = await readOrder(capturedScope.branchId, options.orderId)
            if (isBranchScopeCurrent(capturedScope) && currentOrder.current?.id === options.orderId) {
              setCurrentOrder(authoritative)
            }
          } catch {
            // Keep the failed command evidence and original error visible. Reconciliation never retries the mutation.
          }
        }
        throw caught
      }
    })
    queue.current = task.then(() => undefined, () => undefined)
    return task
  }, [captureBranchScope, isBranchScopeCurrent, runCommand, setCurrentOrder])

  return {
    busySlot,
    clearCommandState,
    commandError,
    runCommand,
    runOrderMutation,
    setCurrentOrder,
    unknownOutcome,
  }
}

export { StaleQueuedOrderMutationError, useOrderMutationQueue }
export type { OrderMutationInput, OrderMutationOptions }
