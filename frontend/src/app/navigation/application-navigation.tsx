import type { MouseEventHandler } from "react"

import { navigationGroups } from "@/app/navigation/navigation-config"
import { NavigationItem } from "@/app/navigation/navigation-item"
import { cn } from "@/lib/utils"
import { useBranchScope } from "@/features/pos/branch-scope-context"

type ApplicationNavigationProps = {
  mode: "mobile" | "responsive" | "top"
  onNavigate?: MouseEventHandler<HTMLAnchorElement>
}

function ApplicationNavigation({ mode, onNavigate }: ApplicationNavigationProps) {
  const { effectiveCapabilities } = useBranchScope()
  const visibleGroups = navigationGroups.map((group) => ({
    ...group,
    items: group.items.filter((item) => !item.requiredCapability || effectiveCapabilities.includes(item.requiredCapability)),
  })).filter((group) => group.items.length > 0)

  return (
    <nav aria-label="Điều hướng ứng dụng" className={mode === "top" ? "flex min-w-max items-center gap-1" : "grid gap-4"}>
      {visibleGroups.map((group, groupIndex) => (
        <div
          key={group.label}
          className={cn(
            mode === "top" ? "flex items-center gap-1" : "grid gap-1",
            groupIndex > 0 && mode === "responsive" && "md:border-t md:pt-4 lg:border-0 lg:pt-0"
          )}
        >
          <p
            className={cn(
              "px-3 text-meta font-semibold tracking-label text-muted-foreground",
              mode === "top" && "sr-only",
              mode === "responsive" && "md:sr-only lg:not-sr-only"
            )}
          >
            {group.label}
          </p>
          <ul className={mode === "top" ? "flex items-center gap-1" : "grid gap-1"}>
            {group.items.map((item) => (
              <li key={item.path}>
                <NavigationItem item={item} mode={mode} onNavigate={onNavigate} />
              </li>
            ))}
          </ul>
        </div>
      ))}
    </nav>
  )
}

export { ApplicationNavigation }
