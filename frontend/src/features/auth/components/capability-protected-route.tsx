import { ShieldX } from "lucide-react"

import { useBranchScope } from "@/features/pos/branch-scope-context"

import type { ReactNode } from "react"

function CapabilityProtectedRoute({ capability, children }: { capability: string; children: ReactNode }) {
  const { effectiveCapabilities, loading } = useBranchScope()

  if (loading) return <p role="status">Đang kiểm tra quyền truy cập…</p>
  if (!effectiveCapabilities.includes(capability)) {
    return <section className="rounded-xl border p-6" role="alert">
      <ShieldX aria-hidden="true" className="mb-3 size-6 text-destructive" />
      <h1 className="text-lg font-semibold">Không có quyền truy cập</h1>
      <p className="mt-1 text-sm text-muted-foreground">
        Vai trò hiện tại không được phép mở khu vực này tại chi nhánh đã chọn.
      </p>
    </section>
  }
  return children
}

export { CapabilityProtectedRoute }
