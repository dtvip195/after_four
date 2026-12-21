import { PosBranchScopeProvider } from "@/features/pos/pos-branch-scope-provider"
import { InventoryPage } from "@/features/inventory/pages/inventory-page"
import { OwnerPlatformShell } from "@/features/owner-admin/components/owner-platform-shell"

function OwnerInventoryPage({ initialTab = "positions" }: { initialTab?: "positions" | "cost" }) {
  const costView = initialTab === "cost"
  return (
    <PosBranchScopeProvider>
      <OwnerPlatformShell
        pageTitle={costView ? "Giá vốn" : "Kho"}
        pageDescription={costView
          ? "Theo dõi giá vốn từ dữ liệu tồn kho, nhận hàng, tiêu hao và doanh số đã có bằng chứng."
          : "Quản lý vật tư, tồn kho, nhận hàng, công thức, kiểm kê và hao hụt trong phạm vi chi nhánh."
        }
      >
        <InventoryPage embedded initialTab={initialTab} />
      </OwnerPlatformShell>
    </PosBranchScopeProvider>
  )
}

export { OwnerInventoryPage }
