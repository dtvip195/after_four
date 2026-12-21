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
      <div className="flex min-h-16 items-center gap-3 px-4 sm:px-5 lg:px-8">
        {operationalWorkspace && !posWorkspace && <MobileNavigation operationalWorkspace />}

        <div className="min-w-0 flex-1">
          <p className={operationalWorkspace ? "hidden text-meta font-semibold tracking-label text-primary-foreground sm:block" : "hidden text-meta font-semibold tracking-label text-brand-clay sm:block"}>
            AFTER FOUR
          </p>
          <p className="truncate text-sm font-semibold sm:mt-0.5 sm:text-base">{pageTitle}</p>
        </div>

        <div className="hidden sm:block"><BranchScopeSelect className={operationalWorkspace ? "border-primary-foreground/30 bg-primary-foreground/10 text-primary-foreground" : undefined} /></div>

        {operationalWorkspace && <><Button variant="ghost" size="icon" aria-label="Làm mới dữ liệu vận hành" title="Làm mới dữ liệu vận hành" disabled={refreshing} onClick={() => { void (posWorkspace ? Promise.all([refresh(), refreshUnread()]) : Promise.resolve(window.location.reload())) }}><RefreshCw aria-hidden="true" className={refreshing ? "animate-spin" : undefined} /></Button>{refreshError && <span role="status" className="text-xs">Không thể làm mới dữ liệu.</span>}</>}

        {operationalWorkspace && <Sheet onOpenChange={(open) => { if (open) void refreshUnread() }}><SheetTrigger asChild><Button variant="ghost" size="icon" className="relative" aria-label={unresolved ? `Mở thông báo, ${unreadCount} chưa đọc, có thao tác cần đối chiếu` : `Mở thông báo, ${unreadCount} chưa đọc`}><Bell aria-hidden="true" />{unreadCount > 0 && <span aria-hidden="true" className="absolute -top-1 -right-1 rounded-full bg-destructive px-1 text-xs text-white">{unreadCount}</span>}{unresolved && <span aria-hidden="true" className="absolute bottom-1 right-1 size-2 rounded-full bg-warning-foreground" />}</Button></SheetTrigger><SheetContent side="right" className="w-[min(24rem,100vw)] overflow-y-auto"><SheetHeader><SheetTitle>Thông báo</SheetTitle><SheetDescription>Thông báo tài khoản và kết quả thao tác.</SheetDescription></SheetHeader><div className="space-y-4 px-4"><CommandOutcomeNotice compact /><NotificationCenter client={notificationClient} onUnreadChange={setUnreadCount} /><Button asChild variant="outline"><Link to={authorityKind === "owner" ? "/owner/notifications" : "/notifications"}>Xem tất cả thông báo</Link></Button></div></SheetContent></Sheet>}

        <DropdownMenu>
          <DropdownMenuTrigger asChild>
            <Button
              type="button"
              variant="ghost"
              className="min-h-target gap-2 px-1.5 sm:px-2"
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
      {operationalWorkspace && <div className="hidden overflow-x-auto border-t border-primary-foreground/15 px-4 py-1.5 lg:block sm:px-5 lg:px-8"><ApplicationNavigation mode="top" /></div>}
    </header>
  )
}

export { AppHeader }
