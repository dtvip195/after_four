import { ChevronDown, LogOut, UserRound } from "lucide-react"
import { useNavigate } from "react-router"

import { MobileNavigation } from "@/app/layout/mobile-navigation"
import { Button } from "@/components/ui/button"
import {
  DropdownMenu,
  DropdownMenuContent,
  DropdownMenuItem,
  DropdownMenuLabel,
  DropdownMenuSeparator,
  DropdownMenuTrigger,
} from "@/components/ui/dropdown-menu"
import { useAuth } from "@/features/auth/auth-context"

type AppHeaderProps = {
  pageTitle: string
}

function AppHeader({ pageTitle }: AppHeaderProps) {
  const { session, signOut } = useAuth()
  const navigate = useNavigate()
  return (
    <header className="sticky top-0 z-30 border-b bg-background/95 backdrop-blur-sm">
      <div className="flex min-h-16 items-center gap-3 px-4 sm:px-5 lg:px-8">
        <MobileNavigation />

        <div className="min-w-0 flex-1">
          <p className="hidden text-meta font-semibold tracking-label text-brand-clay sm:block">
            AFTER FOUR
          </p>
          <p className="truncate text-sm font-semibold sm:mt-0.5 sm:text-base">{pageTitle}</p>
        </div>

        <DropdownMenu>
          <DropdownMenuTrigger asChild>
            <Button
              type="button"
              variant="ghost"
              className="min-h-target gap-2 px-1.5 sm:px-2"
              aria-label="Mở menu người dùng"
            >
              <span className="flex size-8 items-center justify-center rounded-lg bg-secondary text-secondary-foreground">
                <UserRound aria-hidden="true" className="size-4" />
              </span>
              <ChevronDown aria-hidden="true" className="hidden size-4 text-muted-foreground sm:block" />
            </Button>
          </DropdownMenuTrigger>
          <DropdownMenuContent align="end" className="w-60">
            <DropdownMenuLabel>
              <span className="block">Phiên đã xác thực</span>
              <span className="mt-1 block truncate font-mono text-xs font-normal text-muted-foreground">
                {session?.organizationId}
              </span>
            </DropdownMenuLabel>
            <DropdownMenuSeparator />
            <DropdownMenuItem
              className="min-h-target"
              onSelect={() => {
                void signOut().finally(() => navigate("/sign-in", { replace: true }))
              }}
            >
              <LogOut aria-hidden="true" />
              Đăng xuất
            </DropdownMenuItem>
          </DropdownMenuContent>
        </DropdownMenu>
      </div>
    </header>
  )
}

export { AppHeader }
