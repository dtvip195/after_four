import { useEffect, useState } from "react"

function readSecretFragment(name: string) {
  const fragment = new URLSearchParams(window.location.hash.replace(/^#/, ""))
  const query = new URLSearchParams(window.location.search)
  return fragment.get(name) ?? query.get(name) ?? ""
}

function clearSecretLocation(name: string) {
  const query = new URLSearchParams(window.location.search)
  if (window.location.hash || query.has(name)) {
    query.delete(name)
    const safeQuery = query.toString()
    window.history.replaceState(
      window.history.state,
      "",
      `${window.location.pathname}${safeQuery ? `?${safeQuery}` : ""}`,
    )
  }
}

function useSecretFragment(name = "token") {
  const [value, setValue] = useState(() => readSecretFragment(name))
  useEffect(() => clearSecretLocation(name), [name])
  return [value, setValue] as const
}

export { useSecretFragment }
