import type { ComponentProps } from "react"
import { Plus } from "lucide-react"

import { Button } from "@/components/ui/button"
import { cn } from "@/lib/utils"

type IconOnlyAddButtonProps = Omit<ComponentProps<typeof Button>, "aria-label" | "children"> & {
  label: string
}

function IconOnlyAddButton({ label, className, ...props }: IconOnlyAddButtonProps) {
  return (
    <Button
      type="button"
      size="icon-sm"
      variant="outline"
      data-icon-only-add="true"
      aria-label={label}
      title={label}
      className={cn(
        "size-[var(--icon-only-add-size)] min-h-[var(--icon-only-add-size)] min-w-[var(--icon-only-add-size)] shrink-0 rounded-full border-[var(--icon-only-add-border)] bg-[var(--bg-surface)] p-0 text-[var(--brand-primary)] hover:border-[var(--brand-hover)] hover:bg-[var(--brand-soft)] hover:text-[var(--brand-hover)] active:bg-[var(--brand-soft)] focus-visible:ring-3 focus-visible:ring-[var(--focus-ring)]/40 disabled:border-[var(--border-subtle)] disabled:text-[var(--text-secondary)]",
        className,
      )}
      {...props}
    >
      <Plus aria-hidden="true" className="size-4" />
    </Button>
  )
}

export { IconOnlyAddButton }
