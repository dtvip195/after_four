function modifierSummary(value: unknown): string | null {
  if (!Array.isArray(value)) return null

  const labels = value.flatMap((entry) => {
    if (typeof entry === "string") return entry.trim() ? [entry.trim()] : []
    if (typeof entry !== "object" || entry === null || Array.isArray(entry)) return []

    const record = entry as Record<string, unknown>
    const groupName = normalizedText(record.group_name)
    const optionName = normalizedText(record.option_name) ?? normalizedText(record.name)
    const optionNames = Array.isArray(record.option_names)
      ? record.option_names.flatMap((option) => {
          const label = normalizedText(option)
          return label ? [label] : []
        })
      : []
    const selections = optionName ? [optionName] : optionNames
    if (selections.length === 0) return []

    const selectionLabel = selections.join(", ")
    return [groupName ? `${groupName}: ${selectionLabel}` : selectionLabel]
  })

  return labels.length > 0 ? labels.join(" · ") : null
}

function normalizedText(value: unknown): string | null {
  if (typeof value !== "string") return null
  const text = value.trim()
  return text.length > 0 ? text : null
}

export { modifierSummary }
