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
            ? "min-h-target min-w-target border-primary-foreground/30 bg-primary-foreground/10 text-primary-foreground hover:bg-primary-foreground/20 hover:text-primary-foreground"
            : operationalWorkspace
              ? "min-h-target min-w-target border-primary-foreground/30 bg-primary-foreground/10 text-primary-foreground hover:bg-primary-foreground/20 hover:text-primary-foreground lg:hidden"
              : "min-h-target min-w-target md:hidden"}
          aria-label="Mở điều hướng"
        >
          <Menu aria-hidden="true" />
        </Button>
      </SheetTrigger>
      <SheetContent
        side="right"
        className="w-[min(20rem,calc(100vw-2rem))] gap-0 p-0 sm:max-w-xs"
      >
        <SheetHeader className="border-b border-sidebar-border bg-sidebar text-left">
          <div className="flex items-center gap-3 pr-10">
            <span className="flex size-10 shrink-0 items-center justify-center rounded-xl bg-primary text-primary-foreground">
              <Coffee aria-hidden="true" className="size-5" />
            </span>
            <div>
              <SheetTitle>Điều hướng ứng dụng</SheetTitle>
              <SheetDescription>Các khu vực vận hành</SheetDescription>
            </div>
          </div>
        </SheetHeader>
        <div className="border-b border-sidebar-border px-3 py-3 md:hidden">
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
