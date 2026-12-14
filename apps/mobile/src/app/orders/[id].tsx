import { useLocalSearchParams } from "expo-router"

import { OrderDetailScreen } from "@/features/orders/order-detail-screen"

export default function OrderDetailRoute() {
  const { id } = useLocalSearchParams<{ id: string | string[] }>()
  return <OrderDetailScreen orderId={Array.isArray(id) ? id[0] : id} />
}
