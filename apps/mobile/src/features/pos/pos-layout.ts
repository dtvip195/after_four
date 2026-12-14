import { layout } from "@/theme/tokens"

type PosPaneMode = "single" | "two-pane"

function posPaneMode(width: number): PosPaneMode {
  return width >= layout.twoPaneBreakpoint ? "two-pane" : "single"
}

function productColumns(width: number, hasCartPane: boolean) {
  const available = hasCartPane ? Math.max(320, width - 400) : width
  if (available >= 920) return 3
  if (available >= 580) return 2
  return 1
}

export { posPaneMode, productColumns }
export type { PosPaneMode }
