import { View } from "react-native"
import { messages } from "@after-four/contracts"

import { AppText } from "@/components/ui/app-text"
import { Button } from "@/components/ui/button"
import { Card } from "@/components/ui/card"
import { ErrorState, LoadingState } from "@/components/ui/async-state"
import { Screen } from "@/components/ui/screen"
import { useBranch } from "@/features/branch/branch-context"
import { useSession } from "@/features/auth/session-context"
import { spacing } from "@/theme/tokens"

function BranchSelectionScreen() {
  const { directory, loading, error, selectBranch, reload } = useBranch()
  const { signOut } = useSession()

  return (
    <Screen title="Chọn chi nhánh" subtitle="Chỉ hiển thị các chi nhánh mà máy chủ đã cấp quyền.">
      {loading ? <LoadingState label="Đang kiểm tra quyền chi nhánh…" /> : null}
      {error ? <ErrorState message={error} onRetry={() => void reload()} /> : null}
      {!loading && !error ? directory?.brands.map((brand) => (
        <View key={brand.id} style={{ gap: spacing.sm }}>
          <AppText variant="section" weight="semibold">{brand.name}</AppText>
          {brand.branches.map((branch) => (
            <Card key={branch.id}>
              <AppText weight="semibold">{branch.name}</AppText>
              <AppText variant="meta" tone="muted">{branch.timezoneName}</AppText>
              <AppText variant="meta" tone="muted">
                {branch.permissionProfileName} · v{branch.permissionProfileVersion}
              </AppText>
              <Button onPress={() => void selectBranch(branch.id)}>Mở POS</Button>
            </Card>
          ))}
        </View>
      )) : null}
      {!loading && !error && !directory?.brands.length ? (
        <ErrorState message={messages.branch.errors.no_authorized_pos_branch} />
      ) : null}
      <Button variant="ghost" onPress={() => void signOut()}>Đăng xuất</Button>
    </Screen>
  )
}

export { BranchSelectionScreen }
