import { useState } from "react"
import { KeyboardAvoidingView, Platform, View } from "react-native"
import { messages } from "@after-four/contracts"

import { AppText } from "@/components/ui/app-text"
import { Button } from "@/components/ui/button"
import { Card } from "@/components/ui/card"
import { FormField } from "@/components/ui/form-field"
import { Screen } from "@/components/ui/screen"
import { StatusBanner } from "@/components/ui/status"
import { useSession } from "@/features/auth/session-context"
import { environment } from "@/infrastructure/config/environment"
import { spacing } from "@/theme/tokens"

function SignInScreen() {
  const { signIn, message } = useSession()
  const [brandId, setBrandId] = useState(environment.brandId)
  const [username, setUsername] = useState("")
  const [password, setPassword] = useState("")
  const [error, setError] = useState<string | null>(null)
  const [submitting, setSubmitting] = useState(false)

  const submit = async () => {
    if (!brandId.trim() || !username.trim() || !password) {
      setError(messages.authentication.errors.credentials_required)
      return
    }
    setSubmitting(true)
    setError(null)
    try {
      await signIn({ brandId: brandId.trim(), username: username.trim(), password })
      setPassword("")
    } catch (caught: unknown) {
      setError(caught instanceof Error ? caught.message : messages.authentication.errors.sign_in_failed)
    } finally {
      setSubmitting(false)
    }
  }

  return (
    <Screen scroll={false} testID="sign-in-screen">
      <KeyboardAvoidingView
        behavior={Platform.OS === "ios" ? "padding" : undefined}
        style={{ flex: 1, justifyContent: "center", alignItems: "center" }}
      >
        <Card style={{ width: "100%", maxWidth: 480, gap: spacing.md }}>
          <View style={{ gap: spacing.xxs }}>
            <AppText variant="display" weight="bold">AFTER FOUR</AppText>
            <AppText variant="section" tone="muted">Đăng nhập POS</AppText>
          </View>
          {message ? <StatusBanner tone="warning">{message}</StatusBanner> : null}
          {error ? <StatusBanner tone="error">{error}</StatusBanner> : null}
          <FormField
            autoCapitalize="none"
            autoCorrect={false}
            label="Brand ID"
            onChangeText={setBrandId}
            value={brandId}
          />
          <FormField
            autoCapitalize="none"
            autoComplete="username"
            autoCorrect={false}
            label="Mã tài khoản"
            onChangeText={setUsername}
            value={username}
          />
          <FormField
            autoComplete="current-password"
            label="Mật khẩu"
            onChangeText={setPassword}
            onSubmitEditing={() => void submit()}
            secureTextEntry
            value={password}
          />
          <Button loading={submitting} onPress={() => void submit()} testID="sign-in-submit">
            Đăng nhập
          </Button>
          <AppText variant="meta" tone="muted">
            Manager và Staff dùng chung luồng đăng nhập. Quyền truy cập được quyết định bởi Permission Profile tại Branch đã chọn.
          </AppText>
        </Card>
      </KeyboardAvoidingView>
    </Screen>
  )
}

export { SignInScreen }
