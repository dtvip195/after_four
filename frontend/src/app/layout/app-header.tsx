import { useCallback, useEffect, useState, useSyncExternalStore } from "react"
import { Bell, ChevronDown, LogOut, RefreshCw, UserRound } from "lucide-react"
import { Link, useNavigate } from "react-router"

import { MobileNavigation } from "@/app/layout/mobile-navigation"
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
    <header className={posWorkspace
      ? "sticky top-0 z-30 border-b border-white/20 bg-[var(--brand-primary)] text-white"
      : "sticky top-0 z-30 border-b border-[var(--border-strong)] bg-card text-foreground"}>
      <div className={`mx-auto flex w-full min-w-0 items-center gap-2 px-3 sm:gap-3 sm:px-4 lg:px-6 ${posWorkspace ? "min-h-11" : "min-h-12"}`}>
        <Link
          to="/dashboard"
          aria-label={`AFTER FOUR · ${pageTitle}`}
          className={posWorkspace
            ? "flex min-w-0 shrink-0 items-center gap-1.5 rounded-md px-1 py-1 outline-none transition-colors hover:bg-white/10 focus-visible:ring-2 focus-visible:ring-white/80 focus-visible:ring-offset-2 focus-visible:ring-offset-[var(--brand-primary)]"
            : "flex w-[8.5rem] shrink-0 flex-col rounded-md px-1 py-1 outline-none transition-colors hover:bg-muted focus-visible:ring-2 focus-visible:ring-ring focus-visible:ring-offset-2 sm:w-[9.5rem]"}
        >
          <span className={posWorkspace ? "shrink-0 text-meta font-bold tracking-label text-white" : "shrink-0 text-meta font-bold tracking-label text-primary"}>
            AFTER FOUR
          </span>
          {posWorkspace && <span aria-hidden="true" className="text-xs text-white/70">·</span>}
          <span className={posWorkspace ? "truncate text-sm font-semibold text-white" : "truncate text-sm font-semibold"}>{pageTitle}</span>
        </Link>

        <div className="min-w-0 flex-1" aria-hidden="true" />

        <div className="hidden w-40 shrink-0 md:block lg:w-44 xl:w-52">
          <BranchScopeSelect className={posWorkspace
            ? "w-full max-w-none border-white/30 bg-white/10 text-white hover:bg-white/15 [&_svg]:text-white"
            : "w-full max-w-none border-border bg-muted/40 text-foreground"} />
        </div>

        {operationalWorkspace && <><Button variant="ghost" size="icon" className={posWorkspace ? "shrink-0 text-white hover:bg-white/15 hover:text-white" : "shrink-0"} aria-label="Làm mới dữ liệu vận hành" title="Làm mới dữ liệu vận hành" disabled={refreshing} onClick={() => { void (posWorkspace ? Promise.all([refresh(), refreshUnread()]) : Promise.resolve(window.location.reload())) }}><RefreshCw aria-hidden="true" className={refreshing ? "animate-spin" : undefined} /></Button>{refreshError && <span role="status" className="hidden shrink-0 text-xs xl:inline">Không thể làm mới dữ liệu.</span>}</>}

        {operationalWorkspace && <Sheet onOpenChange={(open) => { if (open) void refreshUnread() }}><SheetTrigger asChild><Button variant="ghost" size="icon" className={posWorkspace ? "relative shrink-0 text-white hover:bg-white/15 hover:text-white" : "relative shrink-0"} aria-label={unresolved ? `Mở thông báo, ${unreadCount} chưa đọc, có thao tác cần đối chiếu` : `Mở thông báo, ${unreadCount} chưa đọc`}><Bell aria-hidden="true" />{unreadCount > 0 && <span aria-hidden="true" className="absolute -top-1 -right-1 rounded-md bg-white px-1 text-xs text-[var(--brand-primary)]">{unreadCount}</span>}{unresolved && <span aria-hidden="true" className="absolute bottom-1 right-1 size-2 rounded-sm bg-warning-foreground" />}</Button></SheetTrigger><SheetContent side="right" className="w-[min(24rem,100vw)] overflow-y-auto"><SheetHeader><SheetTitle>Thông báo</SheetTitle><SheetDescription>Thông báo tài khoản và kết quả thao tác.</SheetDescription></SheetHeader><div className="space-y-4 px-4"><CommandOutcomeNotice compact /><NotificationCenter client={notificationClient} onUnreadChange={setUnreadCount} /><Button asChild variant="outline"><Link to={authorityKind === "owner" ? "/owner/notifications" : "/notifications"}>Xem tất cả thông báo</Link></Button></div></SheetContent></Sheet>}

        <DropdownMenu>
          <DropdownMenuTrigger asChild>
            <Button
              type="button"
              variant="ghost"
              className={posWorkspace
                ? "min-h-target shrink-0 gap-2 px-1.5 text-white hover:bg-white/15 hover:text-white sm:px-2"
                : "min-h-target shrink-0 gap-2 px-1.5 sm:px-2"}
              aria-label="Mở danh sách người dùng"
            >
              <UserRound aria-hidden="true" className={posWorkspace ? "size-4 text-white" : "size-4 text-secondary-foreground"} />
              <ChevronDown aria-hidden="true" className={posWorkspace ? "hidden size-4 text-white/80 sm:block" : "hidden size-4 text-muted-foreground sm:block"} />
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
        {operationalWorkspace && <MobileNavigation operationalWorkspace posWorkspace={posWorkspace} />}
      </div>
    </header>
  )
}

export { AppHeader }
