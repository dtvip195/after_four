function brandOperationalLanding(capabilities: readonly string[]) {
  if (capabilities.includes("catalog.read")) return "/menu"
  if (capabilities.includes("pos.orders.create")) return "/pos"
  if (capabilities.includes("pos.orders.read")) return "/dashboard"
  return "/notifications"
}

export { brandOperationalLanding }
