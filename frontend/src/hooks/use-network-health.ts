import { useEffect, useState } from "react"

type NetworkHealth = {
  online: boolean
  healthy: boolean
}

function useNetworkHealth() {
  const [state, setState] = useState<NetworkHealth>(() => ({
    online: typeof navigator === "undefined" ? true : navigator.onLine,
    healthy: true,
  }))

  useEffect(() => {
    let disposed = false
    const updateOnline = () => setState((current) => ({ ...current, online: navigator.onLine }))
    const probe = async () => {
      if (!navigator.onLine) {
        setState({ online: false, healthy: false })
        return
      }
      const controller = new AbortController()
      const timeout = window.setTimeout(() => controller.abort(), 4_000)
      try {
        const response = await fetch("/health/live", { cache: "no-store", credentials: "include", signal: controller.signal })
        if (!disposed) setState({ online: true, healthy: response.ok })
      } catch {
        if (!disposed) setState({ online: true, healthy: false })
      } finally {
        window.clearTimeout(timeout)
      }
    }
    window.addEventListener("online", updateOnline)
    window.addEventListener("offline", updateOnline)
    void probe()
    const timer = window.setInterval(() => void probe(), 60_000)
    return () => {
      disposed = true
      window.removeEventListener("online", updateOnline)
      window.removeEventListener("offline", updateOnline)
      window.clearInterval(timer)
    }
  }, [])

  return state
}

export { useNetworkHealth }
