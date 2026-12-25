import { Minus, Plus } from "lucide-react"

import { Button } from "@/components/ui/button"
import { cn } from "@/lib/utils"

type QuantityControlProps = {
  value: number
  label: string
  onDecrement: () => void
  onIncrement: () => void
  decrementDisabled?: boolean
  incrementDisabled?: boolean
  className?: string
}

function QuantityControl({
  value,
  label,
  onDecrement,
  onIncrement,
  decrementDisabled = false,
  incrementDisabled = false,
  className,
}: QuantityControlProps) {
  return (
    <div
      role="group"
      aria-label={`Điều chỉnh món ${label}`}
      className={cn(
        "inline-flex h-[var(--quantity-control-height)] min-h-target min-w-[var(--quantity-control-min-width)] items-center justify-between gap-1 rounded-full border border-[var(--quantity-control-border)] bg-[var(--bg-surface)] px-1 text-foreground",
        className,
      )}
    >
      <Button
        type="button"
        size="icon-sm"
        variant="ghost"
        className="size-[var(--quantity-control-button-size)] rounded-full text-foreground hover:bg-[var(--brand-soft)] hover:text-[var(--brand-hover)]"
        aria-label={`Giảm ${label}`}
        disabled={decrementDisabled}
        onClick={onDecrement}
      >
        <Minus aria-hidden="true" className="size-4" />
      </Button>
      <output aria-label={`Số lượng ${label}`} className="numeric-data min-w-8 text-center text-sm font-semibold">
        {value}
      </output>
      <Button
        type="button"
        size="icon-sm"
        variant="ghost"
        className="size-[var(--quantity-control-button-size)] rounded-full text-foreground hover:bg-[var(--brand-soft)] hover:text-[var(--brand-hover)]"
        aria-label={`Tăng ${label}`}
        disabled={incrementDisabled}
        onClick={onIncrement}
      >
        <Plus aria-hidden="true" className="size-4" />
      </Button>
    </div>
  )
}

export { QuantityControl }
