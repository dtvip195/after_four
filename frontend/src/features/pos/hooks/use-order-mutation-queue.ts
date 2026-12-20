import { useCallback, useLayoutEffect, useRef, useState } from "react"

import { ApiError, ApiTransportError } from "@/lib/api-client"
import { readOrder } from "@/features/pos/order-api"
import { useBranchScope } from "@/features/pos/branch-scope-context"
import { useCommandIntent } from "@/features/pos/hooks/use-command-intent"

import type { CommandIntentOptions } from "@/features/pos/hooks/use-command-intent"
import type { OrderTaskQueues } from "@/features/pos/lib/order-task-queues"
import type { OrderOperation } from "@/features/pos/types/operations"

type OrderMutationInput = Readonly<{
  branchId: string
  order: OrderOperation | null
  idempotencyKey: string
  assertCurrent: () => void
}>

type OrderMutationOptions<T = OrderOperation> = CommandIntentOptions & Readonly<{
  slot: string
  orderId: string | null
  fingerprint: string | ((order: OrderOperation | null) => string)
  operation: (input: OrderMutationInput) => Promise<T>
  orderFromResult?: (result: T) => OrderOperation | null
}>

class StaleQueuedOrderMutationError extends Error {
  constructor() {
    super("Thao tác đơn đã cũ và không được gửi lại.")
    this.name = "StaleQueuedOrderMutationError"
  }
}

function useOrderMutationQueue(workspaceId: string, queues: OrderTaskQueues) {
  const { branch, captureBranchScope, isBranchScopeCurrent } = useBranchScope()
  const { commandError, runCommand, unknownOutcome } = useCommandIntent()
  const snapshot = useRef<OrderOperation | null>(null)
  const [order, setOrder] = useState<OrderOperation | null>(null)
  const [pending, setPending] = useState(0)
  const mount = useRef(0)
  const mounted = useRef(false)

  useLayoutEffect(() => {
    mount.current += 1
    mounted.current = true
    return () => { mounted.current = false }
  }, [])

  const acceptOrder = useCallback((next: OrderOperation, expectedId: string) => {
    if (next.id !== expectedId || next.branchId !== branch?.id) {
      throw new StaleQueuedOrderMutationError()
    }
    const previous = snapshot.current
    if (previous && previous.id !== next.id) throw new StaleQueuedOrderMutationError()
    if (!previous || next.version >= previous.version) {
      snapshot.current = next
      setOrder(next)
    }
    return snapshot.current!
  }, [branch?.id])

  const runOrderMutation = useCallback(<T,>(options: OrderMutationOptions<T>) => {
    const scope = captureBranchScope()
    const attached = mount.current
    const isAttached = () => mounted.current && attached === mount.current && isBranchScopeCurrent(scope)
    const branchId = scope.branchId
    if (!branchId || !isAttached()) return Promise.reject(new StaleQueuedOrderMutationError())

    setPending((count) => count + 1)
    const lane = options.orderId ?? workspaceId
    return queues.enqueue(`${branchId}:${lane}`, async (isCurrent) => {
      const isValid = () => isCurrent() && isAttached()
      const latest = snapshot.current
      if (!isValid() || (latest?.id ?? null) !== options.orderId) {
        throw new StaleQueuedOrderMutationError()
      }
      const intent = typeof options.fingerprint === "function" ? options.fingerprint(latest) : options.fingerprint
      try {
        const result = await runCommand(
          `${lane}:${options.slot}`,
          intent,
          (idempotencyKey) => options.operation({ branchId, order: latest, idempotencyKey,
            assertCurrent: () => { if (!isValid()) throw new StaleQueuedOrderMutationError() },
          }),
          { ...options, isCurrent: isValid, allowNextIntent: true },
        )
        if (!isValid()) throw new StaleQueuedOrderMutationError()
        const next = options.orderFromResult?.(result)
        if (next) acceptOrder(next, options.orderId ?? next.id)
        return result
      } catch (error: unknown) {
        const staleVersion = error instanceof ApiError && error.status === 409 && error.code === "concurrent_modification"
        if (options.orderId && isValid() && (staleVersion || error instanceof ApiTransportError)) {
          try {
            const authoritative = await readOrder(branchId, options.orderId)
            if (isValid()) acceptOrder(authoritative, options.orderId)
          } catch {
            // Keep the command outcome visible when the authoritative read also fails.
          }
        }
        throw error
      }
    }).finally(() => {
      if (isAttached()) setPending((count) => count - 1)
    })
  }, [acceptOrder, captureBranchScope, isBranchScopeCurrent, queues, runCommand, workspaceId])

  return { order, acceptOrder, busy: pending > 0, commandError, unknownOutcome, runOrderMutation }
}

export { useOrderMutationQueue }
export type { OrderMutationInput, OrderMutationOptions }
