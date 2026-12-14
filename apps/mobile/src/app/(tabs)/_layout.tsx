import { Tabs } from "expo-router"

import { colors } from "@/theme/tokens"

export default function TabLayout() {
  return (
    <Tabs screenOptions={{
      headerShown: false,
      tabBarActiveTintColor: colors.primary,
      tabBarInactiveTintColor: colors.mutedForeground,
      tabBarStyle: { backgroundColor: colors.card, borderTopColor: colors.border },
      tabBarLabelStyle: { fontSize: 12, fontWeight: "600" },
    }}>
      <Tabs.Screen name="pos" options={{ title: "POS" }} />
      <Tabs.Screen name="orders" options={{ title: "Đơn hàng" }} />
      <Tabs.Screen name="operations" options={{ title: "Vận hành" }} />
      <Tabs.Screen name="more" options={{ title: "Thêm" }} />
    </Tabs>
  )
}
