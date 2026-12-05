import type { LucideIcon } from "lucide-react"
import { ChefHat, ClipboardList, Coffee, LayoutDashboard, ReceiptText } from "lucide-react"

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
