import { router } from "expo-router"

import { AppText } from "@/components/ui/app-text"
import { Button } from "@/components/ui/button"
import { Card } from "@/components/ui/card"
import { Screen } from "@/components/ui/screen"
import { useBranch } from "@/features/branch/branch-context"

const workspaces = [
  { title: "Pha chế", detail: "Phiếu và trạng thái món", route: "/preparation", capability: "pos.preparation.work.read" },
  { title: "Bàn giao", detail: "Ready, handoff và vấn đề phục vụ", route: "/handoffs", capability: "pos.preparation.handoff.read" },
  { title: "Máy in", detail: "Print Job, kết quả chưa xác định và reprint", route: "/print-jobs", capability: "pos.print_jobs.read" },
  { title: "Khả dụng", detail: "Stockout theo Variant tại Branch", route: "/availability", capability: "pos.catalog.availability.read" },
  { title: "Ca tiền mặt", detail: "Trạng thái, mở ca và kiểm đếm", route: "/cash-session", capability: "pos.cash.sessions.read" },
  { title: "Khách hàng", detail: "Tìm kiếm và đăng ký hồ sơ POS", route: "/customers", capability: "pos.customers.read" },
] as const

function OperationsScreen() {
  const { branch, hasCapability } = useBranch()
  return (
    <Screen subtitle="Mỗi API tiếp tục được máy chủ kiểm tra capability; thiết bị không quyết định quyền." title={`Vận hành · ${branch?.name ?? ""}`}>
      {workspaces.filter((workspace) => hasCapability(workspace.capability)).map((workspace) => (
        <Card key={workspace.route}>
          <AppText variant="section" weight="semibold">{workspace.title}</AppText>
          <AppText tone="muted">{workspace.detail}</AppText>
          <Button variant="outline" onPress={() => router.push(workspace.route)}>Mở</Button>
        </Card>
      ))}
      <Card>
        <AppText variant="section" weight="semibold">Thao tác đặc quyền</AppText>
        <AppText tone="muted">
          Chốt ngày cuối cùng, phê duyệt hủy/hoàn tiền và sửa dữ liệu nhạy cảm cần passkey/action step-up. Native chưa có liên kết RP/app nên các thao tác này vẫn bị khóa an toàn.
        </AppText>
      </Card>
    </Screen>
  )
}

export { OperationsScreen }
