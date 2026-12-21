import { PosBranchScopeProvider } from "@/features/pos/pos-branch-scope-provider"
import { CustomersPage } from "@/features/customers/pages/customers-page"
import { OwnerPlatformShell } from "@/features/owner-admin/components/owner-platform-shell"

function OwnerCustomersPage() {
  return (
    <PosBranchScopeProvider>
      <OwnerPlatformShell
        pageTitle="Hồ sơ khách hàng và thân thiết"
        pageDescription="Khách hàng khác người dùng và nhân viên. Theo dõi lịch sử mua hàng và doanh thu thật theo phạm vi thương hiệu và chi nhánh đang xem."
      >
        <CustomersPage embedded />
      </OwnerPlatformShell>
    </PosBranchScopeProvider>
  )
}

export { OwnerCustomersPage }
