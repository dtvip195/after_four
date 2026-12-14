import { useLocalSearchParams } from "expo-router"

import { PosScreen } from "@/features/pos/pos-screen"

export default function PosRoute() {
  const { scannedVariantId } = useLocalSearchParams<{ scannedVariantId?: string | string[] }>()
  return <PosScreen scannedVariantId={Array.isArray(scannedVariantId) ? scannedVariantId[0] : scannedVariantId} />
}
