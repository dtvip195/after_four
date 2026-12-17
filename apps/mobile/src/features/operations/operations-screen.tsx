import { router } from "expo-router"

import { AppText } from "@/components/ui/app-text"
import { Button } from "@/components/ui/button"
import { Card } from "@/components/ui/card"
import { Screen } from "@/components/ui/screen"
import { useBranch } from "@/features/branch/branch-context"

const workspaces = [
  { title: "Pha chế", detail: "Phiếu và trạng thái món", route: "/preparation", capability: "pos.preparation.work.read" },
  { title: "Bàn giao", detail: "Món sẵn sàng, bàn giao và vấn đề phục vụ", route: "/handoffs", capability: "pos.preparation.handoff.read" },
  { title: "Máy in", detail: "Lệnh in, kết quả chưa xác định và lần in lại", route: "/print-jobs", capability: "pos.print_jobs.read" },
  { title: "Khả dụng", detail: "Tình trạng hết món theo biến thể tại chi nhánh", route: "/availability", capability: "pos.catalog.availability.read" },
  { title: "Ca tiền mặt", detail: "Trạng thái, mở ca và kiểm đếm", route: "/cash-session", capability: "pos.cash.sessions.read" },
  { title: "Khách hàng", detail: "Tìm kiếm và đăng ký hồ sơ POS", route: "/customers", capability: "pos.customers.read" },
] as const

function OperationsScreen() {
  const { branch, hasCapability } = useBranch()
  return (
    <Screen subtitle="Máy chủ kiểm tra quyền cho mọi yêu cầu; thiết bị không tự quyết định quyền." title={`Vận hành · ${branch?.name ?? ""}`}>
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
          Chốt ngày, phê duyệt hủy/hoàn tiền và sửa dữ liệu nhạy cảm được máy chủ kiểm tra theo Hồ sơ quyền của chi nhánh hiện tại.
        </AppText>
      </Card>
    </Screen>
  )
}

export { OperationsScreen }
