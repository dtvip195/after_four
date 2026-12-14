import { View } from "react-native"

import { AppText } from "@/components/ui/app-text"
import { Button } from "@/components/ui/button"
import { Card } from "@/components/ui/card"
import { Screen } from "@/components/ui/screen"
import { StatusBadge, StatusBanner } from "@/components/ui/status"
import { useSession } from "@/features/auth/session-context"
import { useBranch } from "@/features/branch/branch-context"
import { environment } from "@/infrastructure/config/environment"
import { spacing } from "@/theme/tokens"

function MoreScreen() {
  const { session, lock, signOut } = useSession()
  const { branch, directory, selectBranch } = useBranch()
  return (
    <Screen subtitle="Phiên và phạm vi đều do máy chủ xác minh." title="Thêm">
      <Card>
        <AppText variant="section" weight="semibold">Phiên hiện tại</AppText>
        <AppText>{session?.username}</AppText>
        <AppText variant="meta" tone="muted">User {session?.userId}</AppText>
        <StatusBadge tone="success">Đã xác thực</StatusBadge>
        <View style={{ flexDirection: "row", gap: spacing.sm }}>
          <Button style={{ flex: 1 }} variant="outline" onPress={lock}>Khóa ngay</Button>
          <Button style={{ flex: 1 }} variant="danger" onPress={() => void signOut()}>Đăng xuất</Button>
        </View>
      </Card>
      <Card>
        <AppText variant="section" weight="semibold">Capabilities hiện hành</AppText>
        <AppText variant="meta" tone="muted">
          {branch?.capabilities.join(" · ") || "Không có capability POS được công bố."}
        </AppText>
      </Card>
      <Card>
        <AppText variant="section" weight="semibold">Branch được ủy quyền</AppText>
        {directory?.brands.flatMap((brand) => brand.branches).map((item) => (
          <Button
            key={item.id}
            variant={branch?.id === item.id ? "secondary" : "outline"}
            onPress={() => selectBranch(item.id)}
          >{item.name}</Button>
        ))}
      </Card>
      <Card>
        <AppText variant="section" weight="semibold">Kết nối</AppText>
        <AppText selectable>{environment.apiBaseUrl}</AppText>
        <AppText variant="meta" tone="muted">Production bắt buộc HTTPS.</AppText>
      </Card>
      <StatusBanner tone="warning">
        Passkey native, signing/store credentials và máy in vật lý chưa có dữ liệu cấu hình được phê duyệt. Ứng dụng không tạo đường vòng cho các giới hạn này.
      </StatusBanner>
    </Screen>
  )
}

export { MoreScreen }
