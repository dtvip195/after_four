import type { LucideIcon } from "lucide-react"
import { Bell, CalendarCheck2, ChefHat, ClipboardList, HandPlatter, LayoutDashboard, PackageX, ReceiptText, WalletCards } from "lucide-react"

type NavigationItem = {
  title: string
  path: `/${string}`
  description: string
  icon: LucideIcon
  requiredCapability?: string
}

type NavigationGroup = { label: string; items: NavigationItem[] }

const navigationGroups: NavigationGroup[] = [
  {
    label: "Vận hành",
    items: [
      { title: "Tổng quan", path: "/dashboard", description: "Ảnh chụp đơn hàng và pha chế của chi nhánh.", icon: LayoutDashboard, requiredCapability: "pos.orders.read" },
      { title: "POS", path: "/pos", description: "Thực đơn, đơn nháp và thanh toán tại quầy.", icon: ReceiptText, requiredCapability: "pos.orders.create" },
      { title: "Đơn hàng", path: "/orders", description: "Thanh toán, quyết toán, đối soát và hoàn tiền.", icon: ClipboardList, requiredCapability: "pos.orders.read" },
      { title: "Pha chế", path: "/kitchen", description: "Phiếu pha chế và thực hiện từng món.", icon: ChefHat, requiredCapability: "pos.preparation.work.read" },
      { title: "Bàn giao và in", path: "/service", description: "Món sẵn sàng, bàn giao, biên nhận và in phiếu pha chế.", icon: HandPlatter, requiredCapability: "pos.preparation.handoff.read" },
      { title: "Tạm hết món", path: "/availability", description: "Ghi nhận hết món nhanh tại chi nhánh và khôi phục bán.", icon: PackageX, requiredCapability: "pos.catalog.availability.read" },
      { title: "Tiền mặt", path: "/cash", description: "Ca tiền mặt, bàn giao, kiểm đếm và chênh lệch.", icon: WalletCards, requiredCapability: "pos.cash.sessions.read" },
      { title: "Chốt ngày", path: "/daily-closing", description: "Bản tạm, vấn đề cần xử lý, bản cuối và lịch sử điều chỉnh.", icon: CalendarCheck2, requiredCapability: "pos.reporting.daily_close.read" },
      { title: "Thông báo", path: "/notifications", description: "Sự kiện bảo mật, tài khoản và quản trị.", icon: Bell },
    ],
  },
]

const navigationItems = navigationGroups.flatMap((group) => group.items)
function findNavigationItem(pathname: string) { return navigationItems.find((item) => item.path === pathname) }

export { findNavigationItem, navigationGroups, navigationItems }
export type { NavigationGroup, NavigationItem }
