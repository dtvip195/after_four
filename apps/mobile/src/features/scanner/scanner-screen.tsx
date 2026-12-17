import { useRef, useState } from "react"
import { StyleSheet, View } from "react-native"
import { CameraView, useCameraPermissions, type BarcodeScanningResult } from "expo-camera"
import { router } from "expo-router"
import { messages } from "@after-four/contracts"

import { AppText } from "@/components/ui/app-text"
import { Button } from "@/components/ui/button"
import { Card } from "@/components/ui/card"
import { FormField } from "@/components/ui/form-field"
import { Screen } from "@/components/ui/screen"
import { StatusBanner } from "@/components/ui/status"
import { ScanDebouncer, parseVariantCode } from "@/features/scanner/scan-policy"
import { colors, radius } from "@/theme/tokens"

function ScannerScreen() {
  const [permission, requestPermission] = useCameraPermissions()
  const [message, setMessage] = useState<string | null>(null)
  const [manual, setManual] = useState("")
  const [cameraUnavailable, setCameraUnavailable] = useState(false)
  const [paused, setPaused] = useState(false)
  const debouncer = useRef(new ScanDebouncer())

  const openVariant = (variantId: string) => {
    setPaused(true)
    router.replace({ pathname: "/(tabs)/pos", params: { scannedVariantId: variantId } })
  }

  const handleScan = (result: BarcodeScanningResult) => {
    if (paused) return
    const decision = debouncer.current.decide(result.data)
    if (decision.kind === "duplicate") {
      setMessage(messages.pos.errors.scan_duplicate_ignored)
      return
    }
    if (decision.kind === "invalid") {
      setMessage(messages.pos.errors.scan_invalid_variant)
      return
    }
    openVariant(decision.variantId)
  }

  if (!permission) return <Screen><StatusBanner>Đang kiểm tra quyền camera…</StatusBanner></Screen>
  if (!permission.granted) {
    return (
      <Screen title="Quét mã" subtitle="Camera chỉ dùng để đọc mã; không ghi âm.">
        <StatusBanner tone="warning">Chưa có quyền camera. Bạn vẫn có thể nhập UUID biến thể thủ công.</StatusBanner>
        {permission.canAskAgain ? <Button onPress={() => void requestPermission()}>Cho phép camera</Button> : null}
        <ManualLookup manual={manual} onChange={setManual} onOpen={openVariant} />
      </Screen>
    )
  }

  return (
    <Screen title="Quét mã" subtitle="Máy chủ hiện chỉ hỗ trợ UUID biến thể; mã bán lẻ EAN/UPC chưa có ánh xạ chính thức.">
      {message ? <StatusBanner tone="warning">{message}</StatusBanner> : null}
      {cameraUnavailable ? (
        <StatusBanner tone="error">{messages.pos.errors.camera_unavailable}</StatusBanner>
      ) : (
        <View style={styles.cameraFrame}>
          <CameraView
            barcodeScannerSettings={{ barcodeTypes: ["qr"] }}
            onBarcodeScanned={paused ? undefined : handleScan}
            onMountError={() => setCameraUnavailable(true)}
            style={StyleSheet.absoluteFill}
          />
          <View pointerEvents="none" style={styles.target} />
        </View>
      )}
      <ManualLookup manual={manual} onChange={setManual} onOpen={openVariant} />
      <AppText variant="meta" tone="muted">
        Mã không biết, sai định dạng và mã lặp không bao giờ được ánh xạ tự động sang sản phẩm khác.
      </AppText>
    </Screen>
  )
}

function ManualLookup({ manual, onChange, onOpen }: {
  manual: string
  onChange: (value: string) => void
  onOpen: (variantId: string) => void
}) {
  const parsed = parseVariantCode(manual)
  const [error, setError] = useState<string | null>(null)
  return (
    <Card>
      <AppText variant="section" weight="semibold">Tra cứu thủ công</AppText>
      <FormField error={error} autoCapitalize="none" autoCorrect={false} label="UUID biến thể" onChangeText={(value) => { onChange(value); setError(null) }} value={manual} />
      <Button onPress={() => {
        if (!parsed) {
          setError(manual.trim() ? messages.pos.errors.scan_invalid_variant : messages.validation.errors.required)
          return
        }
        onOpen(parsed)
      }}>Mở sản phẩm</Button>
    </Card>
  )
}

const styles = StyleSheet.create({
  cameraFrame: {
    aspectRatio: 1,
    width: "100%",
    maxWidth: 560,
    alignSelf: "center",
    borderRadius: radius.overlay,
    overflow: "hidden",
    backgroundColor: colors.foreground,
  },
  target: {
    position: "absolute",
    top: "20%",
    left: "20%",
    width: "60%",
    height: "60%",
    borderColor: colors.card,
    borderWidth: 3,
    borderRadius: radius.card,
  },
})

export { ScannerScreen }
