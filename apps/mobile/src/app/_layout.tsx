import { Stack } from "expo-router"
import { messages } from "@after-four/contracts"
import { StatusBar } from "expo-status-bar"
import { View } from "react-native"
import { SafeAreaProvider } from "react-native-safe-area-context"

import { NetworkStatusBanner } from "@/components/network-status-banner"
import { ErrorState, LoadingState } from "@/components/ui/async-state"
import { Button } from "@/components/ui/button"
import { Screen } from "@/components/ui/screen"
import { LockScreen } from "@/features/auth/lock-screen"
import { SessionProvider, useSession } from "@/features/auth/session-context"
import { SignInScreen } from "@/features/auth/sign-in-screen"
import { BranchProvider, useBranch } from "@/features/branch/branch-context"
import { BranchSelectionScreen } from "@/features/branch/branch-selection-screen"
import { CommandRecoveryBanner } from "@/features/command-recovery/command-recovery-banner"
import { CommandRecoveryProvider } from "@/features/command-recovery/command-recovery-context"
import { colors } from "@/theme/tokens"

export default function RootLayout() {
  return (
    <SafeAreaProvider>
      <StatusBar style="dark" />
      <SessionProvider>
        <SessionBoundary />
      </SessionProvider>
    </SafeAreaProvider>
  )
}

function SessionBoundary() {
  const session = useSession()
  if (session.phase === "hydrating") {
    return <Screen scroll={false}><LoadingState label="Đang xác minh phiên bảo mật…" /></Screen>
  }
  if (session.phase === "signed_out") return <SignInScreen />
  if (session.phase === "locked") return <LockScreen />
  if (session.phase === "unavailable") {
    return (
      <Screen scroll={false}>
        <View style={{ flex: 1, justifyContent: "center" }}>
          <ErrorState message={session.message ?? messages.authentication.errors.session_verification_failed} onRetry={() => void session.retryHydration()} />
          <Button variant="ghost" onPress={() => void session.signOut()}>Xóa phiên cục bộ</Button>
        </View>
      </Screen>
    )
  }
  return <BranchProvider><BranchBoundary /></BranchProvider>
}

function BranchBoundary() {
  const { branch, loading, error } = useBranch()
  if (loading || error || !branch) return <BranchSelectionScreen />
  return (
    <CommandRecoveryProvider key={branch.id}>
      <View style={{ flex: 1, backgroundColor: colors.background }}>
        <NetworkStatusBanner />
        <CommandRecoveryBanner />
        {/* A Branch switch destroys every prior Branch-scoped screen and navigation entry. */}
        <Stack key={branch.id} screenOptions={{ headerShown: false, contentStyle: { backgroundColor: colors.background } }}>
          <Stack.Screen name="(tabs)" />
          <Stack.Screen name="orders/[id]" />
          <Stack.Screen name="scanner" options={{ presentation: "modal" }} />
          <Stack.Screen name="preparation/index" />
          <Stack.Screen name="preparation/[id]" />
          <Stack.Screen name="handoffs" />
          <Stack.Screen name="print-jobs" />
          <Stack.Screen name="availability" />
          <Stack.Screen name="cash-session" />
          <Stack.Screen name="customers" />
          <Stack.Screen name="command-recovery" />
        </Stack>
      </View>
    </CommandRecoveryProvider>
  )
}

export { SessionBoundary }
