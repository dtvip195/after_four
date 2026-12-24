import { useState } from "react"
import { Coffee, Menu, Palette } from "lucide-react"
import { Link } from "react-router"

import { ApplicationNavigation } from "@/app/navigation/application-navigation"
import { Button } from "@/components/ui/button"
import { BranchScopeSelect } from "@/features/pos/components/branch-scope-select"
import {
  Sheet,
  SheetContent,
  SheetDescription,
  SheetHeader,
  SheetTitle,
  SheetTrigger,
} from "@/components/ui/sheet"

function MobileNavigation({ posWorkspace = false, operationalWorkspace = false }: { posWorkspace?: boolean; operationalWorkspace?: boolean }) {
  const [open, setOpen] = useState(false)

  return (
    <Sheet open={open} onOpenChange={setOpen}>
      <SheetTrigger asChild>
        <Button
          type="button"
          variant="outline"
          size="icon"
          className={posWorkspace
            ? "min-h-target min-w-target border-white/30 bg-white/10 text-white hover:bg-white/20 hover:text-white"
            : operationalWorkspace
              ? "min-h-target min-w-target border-border bg-card text-foreground hover:bg-muted hover:text-foreground"
            : "min-h-target min-w-target lg:hidden"}
          aria-label="Mở điều hướng"
        >
          <Menu aria-hidden="true" />
        </Button>
      </SheetTrigger>
      <SheetContent
        side="right"
        className="public-theme w-[min(20rem,calc(100vw-2rem))] gap-0 border-sidebar-border bg-sidebar p-0 text-sidebar-foreground sm:max-w-xs"
      >
        <SheetHeader className="border-b border-border bg-card text-left text-foreground">
          <div className="flex items-center gap-3 pr-10">
            <Coffee aria-hidden="true" className="size-5 shrink-0 text-primary" />
            <div>
              <SheetTitle className="text-foreground">Điều hướng ứng dụng</SheetTitle>
              <SheetDescription className="text-muted-foreground">Các khu vực vận hành</SheetDescription>
            </div>
          </div>
        </SheetHeader>
        <div className="border-b border-sidebar-border px-3 py-3 lg:hidden">
          <p className="mb-1.5 text-xs font-medium text-muted-foreground">Chi nhánh vận hành</p>
          <BranchScopeSelect />
        </div>
        <div className="min-h-0 flex-1 overflow-y-auto px-3 py-5">
          <ApplicationNavigation mode="mobile" onNavigate={() => setOpen(false)} />
        </div>
        <div className="border-t border-sidebar-border p-3">
          <Button asChild variant="ghost" className="min-h-target w-full justify-start">
            <Link to="/design-system" onClick={() => setOpen(false)}>
              <Palette aria-hidden="true" />
              Hệ thống thiết kế
            </Link>
          </Button>
        </div>
      </SheetContent>
    </Sheet>
  )
}

export { MobileNavigation }
