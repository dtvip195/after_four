import {
  Activity, Bell, Building2, FileClock, Gauge, KeyRound, Settings2,
  Shield, UsersRound,
} from "lucide-react"

const platformNavigation = [
  { id: "overview", label: "Tổng quan", icon: Gauge },
  { id: "brands", label: "Thương hiệu", icon: Building2 },
  { id: "owners", label: "Chủ sở hữu", icon: UsersRound },
  { id: "security", label: "Trung tâm bảo mật", icon: KeyRound },
  { id: "notifications", label: "Thông báo", icon: Bell },
  { id: "audit", label: "Nhật ký kiểm toán toàn hệ thống", icon: FileClock },
  { id: "support", label: "Quyền hỗ trợ", icon: Shield },
  { id: "settings", label: "Cài đặt nền tảng", icon: Settings2 },
  { id: "operations", label: "Hỗ trợ và vận hành", icon: Activity },
] as const

type PlatformSection = typeof platformNavigation[number]["id"]

export { platformNavigation }
export type { PlatformSection }
