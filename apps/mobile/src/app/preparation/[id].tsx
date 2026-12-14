import { useLocalSearchParams } from "expo-router"

import { PreparationDetailScreen } from "@/features/preparation/preparation-detail-screen"

export default function PreparationDetailRoute() {
  const { id } = useLocalSearchParams<{ id: string | string[] }>()
  return <PreparationDetailScreen ticketId={Array.isArray(id) ? id[0] : id} />
}
