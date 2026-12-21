import { useEffect, useRef, useState } from "react"

type OperationalStreamEvent = {
  type: string
  id: string
  updated_at: string
}

type StreamStatus = "disabled" | "connecting" | "connected" | "disconnected"

function useOperationalEventStream(
  branchId: string | undefined,
  onEvent: (event: OperationalStreamEvent) => void
) {
  const callbackRef = useRef(onEvent)
  const eventCursorRef = useRef<string | null>(null)
  const [status, setStatus] = useState<StreamStatus>(branchId ? "connecting" : "disabled")

  useEffect(() => {
    callbackRef.current = onEvent
  }, [onEvent])

  useEffect(() => {
    if (!branchId) {
      return
    }

    eventCursorRef.current = null

    const source = new EventSource(`/api/v1/branches/${branchId}/operational-stream`, { withCredentials: true })
    const eventTypes = ["preparation_ticket.created", "preparation_ticket.updated", "order.updated"]
    source.onopen = () => setStatus("connected")
    source.onerror = () => setStatus("disconnected")
    const listeners = eventTypes.map((type) => {
      const listener = (event: Event) => {
        try {
          const parsed: unknown = JSON.parse((event as MessageEvent<string>).data)
          if (parsed && typeof parsed === "object" && "type" in parsed && "id" in parsed && "updated_at" in parsed &&
            typeof parsed.type === "string" && typeof parsed.id === "string" && typeof parsed.updated_at === "string") {
            const next = parsed as OperationalStreamEvent
            const cursor = `${next.updated_at}:${next.id}`
            if (!eventCursorRef.current || cursor > eventCursorRef.current) {
              eventCursorRef.current = cursor
              callbackRef.current(next)
            }
          }
        } catch {
          // A malformed notification cannot be used as resource state. The
          // regular read fallback remains authoritative.
        }
      }
      source.addEventListener(type, listener)
      return () => source.removeEventListener(type, listener)
    })
    return () => {
      listeners.forEach((remove) => remove())
      source.close()
    }
  }, [branchId])

  return status
}

export { useOperationalEventStream }
export type { OperationalStreamEvent, StreamStatus }
