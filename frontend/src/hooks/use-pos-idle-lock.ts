import { useEffect, useState } from "react"

const DEFAULT_IDLE_MS = 15 * 60 * 1000
const WARNING_MS = 60 * 1000

function usePosIdleLock({ onLock, idleMs = DEFAULT_IDLE_MS }: {
  onLock: () => void
  idleMs?: number
}) {
  const [remainingMs, setRemainingMs] = useState<number | null>(null)

  useEffect(() => {
    let lastActivityAt = Date.now()
    let locked = false

    const markActivity = () => {
      if (locked) return
      lastActivityAt = Date.now()
      setRemainingMs(null)
    }
    const checkIdle = () => {
      if (locked) return
      const remaining = idleMs - (Date.now() - lastActivityAt)
      if (remaining <= 0) {
        locked = true
        setRemainingMs(0)
        onLock()
        return
      }
      setRemainingMs(remaining <= WARNING_MS ? remaining : null)
    }

    window.addEventListener("pointerdown", markActivity)
    window.addEventListener("keydown", markActivity)
    window.addEventListener("touchstart", markActivity)
    const interval = window.setInterval(checkIdle, 1000)
    return () => {
      window.removeEventListener("pointerdown", markActivity)
      window.removeEventListener("keydown", markActivity)
      window.removeEventListener("touchstart", markActivity)
      window.clearInterval(interval)
    }
  }, [idleMs, onLock])

  return { remainingMs }
}

export { usePosIdleLock }
