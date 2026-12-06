import {
  Activity, Bell, Building2, FileClock, Gauge, KeyRound, Network, Settings2,
  Shield, UserRoundCog, UsersRound,
} from "lucide-react"

const platformNavigation = [
  { id: "overview", label: "Overview", icon: Gauge },
  { id: "brands", label: "Brands", icon: Building2 },
  { id: "owners", label: "Owners", icon: UsersRound },
  { id: "organizations", label: "Organizations", icon: Network },
  { id: "accounts", label: "Account directory", icon: UserRoundCog },
  { id: "security", label: "Security center", icon: KeyRound },
  { id: "notifications", label: "Notifications", icon: Bell },
  { id: "audit", label: "Global audit log", icon: FileClock },
  { id: "support", label: "Support access", icon: Shield },
  { id: "settings", label: "Platform settings", icon: Settings2 },
  { id: "operations", label: "Support & operations", icon: Activity },
] as const

type PlatformSection = typeof platformNavigation[number]["id"]

export { platformNavigation }
export type { PlatformSection }
