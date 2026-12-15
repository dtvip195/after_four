import { useCallback, useEffect, useState } from "react"
import { messages } from "@after-four/contracts"

import { readCatalogContexts } from "@/features/catalog/catalog-api"
import { ApiError } from "@/lib/api-client"

import type { CatalogContextDirectory } from "@/features/catalog/types/catalog"

function useCatalogContexts() {
  const [directory, setDirectory] = useState<CatalogContextDirectory | null>(null)
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState<ApiError | null>(null)

  const reload = useCallback(async () => {
    setLoading(true)
    setError(null)
    try {
      setDirectory(await readCatalogContexts())
    } catch (caught: unknown) {
      setDirectory(null)
      setError(
        caught instanceof ApiError
          ? caught
          : new ApiError(500, { error: { message: messages.catalog.errors.operational_context_load_failed } })
      )
    } finally {
      setLoading(false)
    }
  }, [])

  useEffect(() => {
    let active = true
    void readCatalogContexts()
      .then((value) => {
        if (active) setDirectory(value)
      })
      .catch((caught: unknown) => {
        if (!active) return
        setDirectory(null)
        setError(
          caught instanceof ApiError
            ? caught
            : new ApiError(500, { error: { message: messages.catalog.errors.operational_context_load_failed } })
        )
      })
      .finally(() => {
        if (active) setLoading(false)
      })
    return () => {
      active = false
    }
  }, [reload])

  return { directory, error, loading, reload }
}

export { useCatalogContexts }
