import type { LucideIcon } from "lucide-react"
import { Bell, CalendarCheck2, ChefHat, ClipboardList, Coffee, HandPlatter, LayoutDashboard, PackageX, ReceiptText, ShieldCheck, UsersRound, WalletCards, Warehouse } from "lucide-react"

type NavigationItem = {
  title: string
  path: `/${string}`
  description: string
  icon: LucideIcon
}

type NavigationGroup = { label: string; items: NavigationItem[] }

const navigationGroups: NavigationGroup[] = [
  {
    label: "Vận hành",
    items: [
      { title: "Tổng quan", path: "/dashboard", description: "Ảnh chụp Orders và Preparation của Branch.", icon: LayoutDashboard },
      { title: "POS", path: "/pos", description: "Menu, draft Order và thanh toán tại quầy.", icon: ReceiptText },
      { title: "Đơn hàng", path: "/orders", description: "Payment, settlement, reconciliation và refund.", icon: ClipboardList },
      { title: "Pha chế", path: "/kitchen", description: "Preparation tickets và item execution.", icon: ChefHat },
      { title: "Bàn giao & in", path: "/service", description: "Ready, handoff, receipt và preparation printing.", icon: HandPlatter },
      { title: "Tạm hết món", path: "/availability", description: "Branch stockout nhanh và khôi phục bán.", icon: PackageX },
      { title: "Kho & giá vốn", path: "/inventory", description: "Material, Recipe, receiving, stocktake, waste và cost visibility.", icon: Warehouse },
      { title: "Customer & Loyalty", path: "/customers", description: "Profile, consent, purchase history và điểm thưởng.", icon: UsersRound },
      { title: "Tiền mặt", path: "/cash", description: "Cash Session, custody, count và variance.", icon: WalletCards },
      { title: "Daily Closing", path: "/daily-closing", description: "Provisional, blockers, final và correction history.", icon: CalendarCheck2 },
      { title: "Thông báo", path: "/notifications", description: "Sự kiện bảo mật, tài khoản và quản trị.", icon: Bell },
      { title: "Bảo mật", path: "/security", description: "Passkey, Session MFA và xác minh thao tác.", icon: ShieldCheck },
    ],
  },
  {
    label: "Catalog",
    items: [
      { title: "Menu", path: "/menu", description: "Quản trị Catalog, giá và Branch assortment.", icon: Coffee },
    ],
  },
]

const navigationItems = navigationGroups.flatMap((group) => group.items)
function findNavigationItem(pathname: string) { return navigationItems.find((item) => item.path === pathname) }

export { findNavigationItem, navigationGroups, navigationItems }
export type { NavigationGroup, NavigationItem }
