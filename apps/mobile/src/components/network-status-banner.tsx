import { useNetworkState } from "expo-network"

import { StatusBanner } from "@/components/ui/status"

function NetworkStatusBanner() {
  const network = useNetworkState()
  const offline = network.isConnected === false || network.isInternetReachable === false
  if (!offline) return null

  return (
    <StatusBanner tone="warning">
      Đang ngoại tuyến. Dữ liệu hiển thị có thể cũ; ứng dụng sẽ không gửi lệnh tài chính tự động.
    </StatusBanner>
  )
}

export { NetworkStatusBanner }
