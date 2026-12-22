import { MapPin } from "lucide-react"

import {
  Select,
  SelectContent,
  SelectGroup,
  SelectItem,
  SelectLabel,
  SelectTrigger,
  SelectValue,
} from "@/components/ui/select"
import { useBranchScope } from "@/features/pos/branch-scope-context"
import { cn } from "@/lib/utils"

function BranchScopeSelect({ className }: { className?: string }) {
  const scope = useBranchScope()
  if (scope.loading) return <span className="text-xs text-muted-foreground">Đang xác minh Chi nhánh…</span>
  const hasMemberships = scope.directory?.brands.some((brand) => brand.branches.length > 0)
  if (!hasMemberships) return <span className="text-xs font-medium text-destructive">Không có Chi nhánh được cấp quyền</span>
  return (
    <Select value={scope.branch?.id ?? ""} onValueChange={scope.selectBranch}>
      <SelectTrigger className={cn("min-h-target w-full max-w-none sm:max-w-64", className)} aria-label="Chi nhánh vận hành">
        <MapPin aria-hidden="true" />
        <SelectValue placeholder="Chọn Chi nhánh được cấp quyền" />
      </SelectTrigger>
      <SelectContent align="end">
        {scope.directory?.brands.map((brand) => (
          <SelectGroup key={brand.id}>
            <SelectLabel>{brand.name}</SelectLabel>
            {brand.branches.map((branch) => (
              <SelectItem key={branch.id} value={branch.id}>{branch.name}</SelectItem>
            ))}
          </SelectGroup>
        ))}
      </SelectContent>
    </Select>
  )
}

export { BranchScopeSelect }
