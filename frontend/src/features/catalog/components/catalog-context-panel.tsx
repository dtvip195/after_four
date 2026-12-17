import { Building2, MapPin, RefreshCw, ShieldAlert } from "lucide-react"

import { Alert, AlertDescription, AlertTitle } from "@/components/ui/alert"
import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { Label } from "@/components/ui/label"
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from "@/components/ui/select"
import { ApiError } from "@/lib/api-client"

import type { CatalogContextDirectory } from "@/features/catalog/types/catalog"

type CatalogContextPanelProps = {
  directory: CatalogContextDirectory | null
  loading: boolean
  error: ApiError | null
  brandId: string
  branchId: string
  onBrandChange: (value: string) => void
  onBranchChange: (value: string) => void
  onRetry: () => void
}

function CatalogContextPanel({
  directory,
  loading,
  error,
  brandId,
  branchId,
  onBrandChange,
  onBranchChange,
  onRetry,
}: CatalogContextPanelProps) {
  if (error) {
    return (
      <Alert variant="destructive">
        <ShieldAlert aria-hidden="true" />
        <AlertTitle>Không tải được phạm vi</AlertTitle>
        <AlertDescription>
          {error.status === 403
            ? "Phiên hiện tại không có quyền đọc danh mục. Không có phạm vi Thương hiệu/Chi nhánh nào được suy đoán ở phía trình duyệt."
            : error.message}
          <Button type="button" variant="outline" size="sm" className="mt-3" onClick={onRetry}>
            <RefreshCw aria-hidden="true" /> Thử lại
          </Button>
        </AlertDescription>
      </Alert>
    )
  }

  const selectedBrand = directory?.brands.find((brand) => brand.id === brandId)
  return (
    <Card>
      <CardHeader>
        <CardTitle>Phạm vi được máy chủ xác nhận</CardTitle>
        <CardDescription>
          {loading ? "Đang tải…" : directory?.scopeName ?? "Chưa có phạm vi"}
        </CardDescription>
      </CardHeader>
      <CardContent className="grid gap-4 md:grid-cols-2">
        <div className="space-y-2">
          <Label htmlFor="brand-context"><Building2 aria-hidden="true" className="mr-1 inline size-4" />Thương hiệu</Label>
          <Select value={brandId} onValueChange={onBrandChange} disabled={loading || !directory}>
            <SelectTrigger id="brand-context" className="w-full">
              <SelectValue placeholder="Chọn Thương hiệu" />
            </SelectTrigger>
            <SelectContent>
              {directory?.brands.map((brand) => (
                <SelectItem key={brand.id} value={brand.id}>{brand.name}</SelectItem>
              ))}
            </SelectContent>
          </Select>
        </div>
        <div className="space-y-2">
          <Label htmlFor="branch-context"><MapPin aria-hidden="true" className="mr-1 inline size-4" />Chi nhánh</Label>
          <Select value={branchId} onValueChange={onBranchChange} disabled={!selectedBrand}>
            <SelectTrigger id="branch-context" className="w-full">
              <SelectValue placeholder="Chọn Chi nhánh" />
            </SelectTrigger>
            <SelectContent>
              {selectedBrand?.branches.map((branch) => (
                <SelectItem key={branch.id} value={branch.id}>{branch.name}</SelectItem>
              ))}
            </SelectContent>
          </Select>
        </div>
      </CardContent>
    </Card>
  )
}

export { CatalogContextPanel }
