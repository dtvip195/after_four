import { useState } from "react"

import type { FieldErrors } from "@/components/ui/form-validation"

function useFormValidation<Field extends string>() {
  const [fieldErrors, setFieldErrors] = useState<FieldErrors<Field>>({})
  function applyFieldErrors(errors: FieldErrors<Field>) {
    setFieldErrors(errors)
    return Object.keys(errors).length === 0
  }

  function clearFieldError(field: Field) {
    setFieldErrors((current) => {
      const next = { ...current }
      delete next[field]
      return next
    })
  }

  return { applyFieldErrors, clearFieldError, fieldErrors }
}

export { useFormValidation }
