import { useState } from "react"
import { View } from "react-native"
import { messages } from "@after-four/contracts"

import { AppText } from "@/components/ui/app-text"
import { Button } from "@/components/ui/button"
import { Card } from "@/components/ui/card"
import { FormField } from "@/components/ui/form-field"
import { Screen } from "@/components/ui/screen"
import { StatusBanner } from "@/components/ui/status"
import { useSession } from "@/features/auth/session-context"
import { spacing } from "@/theme/tokens"

function LockScreen() {
  const { session, unlock, signOut } = useSession()
  const [password, setPassword] = useState("")
  const [error, setError] = useState<string | null>(null)
  const [submitting, setSubmitting] = useState(false)

  const submit = async () => {
    if (!password) {
      setError(messages.validation.errors.required)
      return
    }
    setSubmitting(true)
    setError(null)
    try {
      await unlock(password)
      setPassword("")
    } catch (caught: unknown) {
      setError(caught instanceof Error ? caught.message : messages.authentication.errors.reauthentication_failed)
    } finally {
      setSubmitting(false)
    }
  }

  return (
    <Screen scroll={false} testID="lock-screen">
      <View style={{ flex: 1, justifyContent: "center", alignItems: "center" }}>
        <Card style={{ width: "100%", maxWidth: 480, gap: spacing.md }}>
          <AppText variant="page" weight="bold">POS đã khóa</AppText>
          <AppText tone="muted">
            Phiên đã khóa sau 2 phút không hoạt động. Xác thực lại tài khoản {session?.username ?? "hiện tại"}.
          </AppText>
          {error ? <StatusBanner tone="error">{error}</StatusBanner> : null}
          <FormField
            autoComplete="current-password"
            label="Mật khẩu"
            error={error === messages.validation.errors.required ? error : null}
            onChangeText={(value) => { setPassword(value); setError(null) }}
            onSubmitEditing={() => void submit()}
            secureTextEntry
            value={password}
          />
          <Button loading={submitting} onPress={() => void submit()}>Mở khóa</Button>
          <Button variant="ghost" onPress={() => void signOut()}>Đăng xuất</Button>
        </Card>
      </View>
    </Screen>
  )
}

export { LockScreen }
