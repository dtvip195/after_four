import { useCallback, useEffect, useState, useSyncExternalStore } from "react"
import { Bell, ChevronDown, LogOut, RefreshCw, UserRound } from "lucide-react"
import { Link, useNavigate } from "react-router"

import { MobileNavigation } from "@/app/layout/mobile-navigation"
import { ApplicationNavigation } from "@/app/navigation/application-navigation"
import { BranchScopeSelect } from "@/features/pos/components/branch-scope-select"
import { Button } from "@/components/ui/button"
import {
  DropdownMenu,
  DropdownMenuContent,
  DropdownMenuItem,
  DropdownMenuLabel,
  DropdownMenuSeparator,
  DropdownMenuTrigger,
} from "@/components/ui/dropdown-menu"
import { useBrandOperationalAuth } from "@/features/auth/use-brand-operational-auth"
import { CommandOutcomeNotice } from "@/features/pos/components/command-outcome-notice"
import { commandOutcomeStore } from "@/features/pos/lib/command-outcome-store"
import { Sheet, SheetContent, SheetDescription, SheetHeader, SheetTitle, SheetTrigger } from "@/components/ui/sheet"
import { createNotificationClient } from "@/features/notifications/notification-api"
import { NotificationCenter } from "@/features/notifications/notification-center"
import { ownerRequest } from "@/features/owner-admin/owner-api"
import { apiRequest, hasCsrfToken } from "@/lib/api-client"
import { hasOwnerCsrfToken } from "@/lib/api-client"
import { usePosRefresh } from "@/features/pos/pos-refresh-context"

// The badge is an optional read model. A missing inbox must surface in the
// panel without logging the operator out of an otherwise valid session.
const ownerNotifications = createNotificationClient("/api/v1/owner/notifications", ownerRequest, hasOwnerCsrfToken, false)
const workforceNotifications = createNotificationClient("/api/v1/workforce/notifications", apiRequest, hasCsrfToken, false)

type AppHeaderProps = {
  pageTitle: string
  posWorkspace?: boolean
  operationalWorkspace?: boolean
}

function AppHeader({ pageTitle, posWorkspace = false, operationalWorkspace = false }: AppHeaderProps) {
  const { authorityKind, session, signOut } = useBrandOperationalAuth()
  const navigate = useNavigate()
  const [signOutError, setSignOutError] = useState<string | null>(null)
  const [unreadCount, setUnreadCount] = useState(0)
  const { refresh, refreshing, error: refreshError } = usePosRefresh()
  const notificationClient = authorityKind === "owner" ? ownerNotifications : workforceNotifications
  const refreshUnread = useCallback(async () => {
    try { const result = await notificationClient.read(1, 1); setUnreadCount(result.unreadCount) } catch { /* Inbox errors are shown when opened. */ }
  }, [notificationClient])
  useEffect(() => {
    if (!operationalWorkspace) return
    queueMicrotask(() => { void refreshUnread() })
    const timer = window.setInterval(() => { void refreshUnread() }, 60000)
    return () => window.clearInterval(timer)
  }, [operationalWorkspace, refreshUnread])
  const outcomes = useSyncExternalStore(commandOutcomeStore.subscribe, commandOutcomeStore.snapshot, commandOutcomeStore.snapshot)
  const unresolved = outcomes.some((outcome) => outcome.status === "unknown" || outcome.status === "reconciling" || (outcome.status === "reconciled" && outcome.reconciledOutcome === "unknown"))
  return (
    <header className={operationalWorkspace ? "sticky top-0 z-30 border-b border-white/15 bg-primary text-primary-foreground" : "sticky top-0 z-30 border-b bg-background/95 backdrop-blur-sm"}>
      <div className="mx-auto flex min-h-16 w-full min-w-0 items-center gap-2 px-3 sm:gap-3 sm:px-4 lg:px-6">
        {operationalWorkspace && !posWorkspace && <MobileNavigation operationalWorkspace />}

        <Link
          to="/dashboard"
          aria-label={`AFTER FOUR · ${pageTitle}`}
          className="flex w-[8.5rem] shrink-0 flex-col rounded-md px-1 py-1 outline-none transition-colors hover:bg-primary-foreground/10 focus-visible:ring-2 focus-visible:ring-primary-foreground/80 focus-visible:ring-offset-2 focus-visible:ring-offset-primary sm:w-[9.5rem]"
        >
          <span className={operationalWorkspace ? "text-meta font-bold tracking-label text-primary-foreground" : "text-meta font-bold tracking-label text-brand-clay"}>
            AFTER FOUR
          </span>
          <span className="truncate text-sm font-semibold sm:text-base">{pageTitle}</span>
        </Link>

        {operationalWorkspace && (
          <div
            className="hidden min-w-0 flex-1 overflow-x-auto overscroll-x-contain lg:block [scrollbar-width:thin]"
            aria-label="Điều hướng vận hành"
          >
            <ApplicationNavigation mode="top" />
          </div>
        )}

        <div className="hidden w-44 shrink-0 lg:block xl:w-52">
          <BranchScopeSelect className={operationalWorkspace ? "w-full max-w-none border-primary-foreground/30 bg-primary-foreground/10 text-primary-foreground" : "w-full max-w-none"} />
        </div>

        {operationalWorkspace && <><Button variant="ghost" size="icon" className="shrink-0" aria-label="Làm mới dữ liệu vận hành" title="Làm mới dữ liệu vận hành" disabled={refreshing} onClick={() => { void (posWorkspace ? Promise.all([refresh(), refreshUnread()]) : Promise.resolve(window.location.reload())) }}><RefreshCw aria-hidden="true" className={refreshing ? "animate-spin" : undefined} /></Button>{refreshError && <span role="status" className="hidden shrink-0 text-xs xl:inline">Không thể làm mới dữ liệu.</span>}</>}

        {operationalWorkspace && <Sheet onOpenChange={(open) => { if (open) void refreshUnread() }}><SheetTrigger asChild><Button variant="ghost" size="icon" className="relative shrink-0" aria-label={unresolved ? `Mở thông báo, ${unreadCount} chưa đọc, có thao tác cần đối chiếu` : `Mở thông báo, ${unreadCount} chưa đọc`}><Bell aria-hidden="true" />{unreadCount > 0 && <span aria-hidden="true" className="absolute -top-1 -right-1 rounded-full bg-destructive px-1 text-xs text-white">{unreadCount}</span>}{unresolved && <span aria-hidden="true" className="absolute bottom-1 right-1 size-2 rounded-full bg-warning-foreground" />}</Button></SheetTrigger><SheetContent side="right" className="w-[min(24rem,100vw)] overflow-y-auto"><SheetHeader><SheetTitle>Thông báo</SheetTitle><SheetDescription>Thông báo tài khoản và kết quả thao tác.</SheetDescription></SheetHeader><div className="space-y-4 px-4"><CommandOutcomeNotice compact /><NotificationCenter client={notificationClient} onUnreadChange={setUnreadCount} /><Button asChild variant="outline"><Link to={authorityKind === "owner" ? "/owner/notifications" : "/notifications"}>Xem tất cả thông báo</Link></Button></div></SheetContent></Sheet>}

        <DropdownMenu>
          <DropdownMenuTrigger asChild>
            <Button
              type="button"
              variant="ghost"
              className="min-h-target shrink-0 gap-2 px-1.5 sm:px-2"
              aria-label="Mở danh sách người dùng"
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
                {session ? "Đang hoạt động" : "Chưa xác minh phiên"}
              </span>
            </DropdownMenuLabel>
            <DropdownMenuSeparator />
            <DropdownMenuItem
              className="min-h-target"
              onSelect={() => {
                setSignOutError(null)
                void signOut()
                  .then(() => navigate(authorityKind === "owner" ? "/owner/sign-in" : "/sign-in", { replace: true }))
                  .catch((caught: unknown) => {
                    setSignOutError(caught instanceof Error ? caught.message : "Không thể xác nhận đăng xuất.")
                  })
              }}
            >
              <LogOut aria-hidden="true" />
              Đăng xuất
            </DropdownMenuItem>
            {signOutError && (
              <p role="alert" className="px-2 py-1.5 text-xs text-destructive">{signOutError}</p>
            )}
          </DropdownMenuContent>
        </DropdownMenu>
        {operationalWorkspace && posWorkspace && <MobileNavigation operationalWorkspace posWorkspace />}
      </div>
    </header>
  )
}

export { AppHeader }
