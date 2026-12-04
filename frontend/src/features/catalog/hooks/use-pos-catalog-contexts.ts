import { useCallback, useEffect, useState } from "react"

import { readPosCatalogContexts } from "@/features/catalog/catalog-api"
import { ApiError } from "@/lib/api-client"

import type { CatalogContextDirectory } from "@/features/catalog/types/catalog"

function usePosCatalogContexts() {
  const [directory, setDirectory] = useState<CatalogContextDirectory | null>(null)
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState<ApiError | null>(null)

  const reload = useCallback(async () => {
    setLoading(true)
    setError(null)
    try {
      setDirectory(await readPosCatalogContexts())
    } catch (caught: unknown) {
      setDirectory(null)
      setError(caught instanceof ApiError ? caught : new ApiError(500, { error: { message: "Không thể tải Branch POS." } }))
    } finally {
      setLoading(false)
    }
  }, [])

  useEffect(() => {
    let active = true
    void readPosCatalogContexts()
      .then((value) => {
        if (active) setDirectory(value)
      })
      .catch((caught: unknown) => {
        if (!active) return
        setDirectory(null)
        setError(
          caught instanceof ApiError
            ? caught
            : new ApiError(500, { error: { message: "Không thể tải Branch POS." } })
        )
      })
      .finally(() => {
        if (active) setLoading(false)
      })
    return () => {
      active = false
    }
  }, [reload])

  return { directory, loading, error, reload }
}

export { usePosCatalogContexts }
