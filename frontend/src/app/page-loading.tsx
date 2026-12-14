import { Coffee } from "lucide-react"

function PageLoading() {
  return <main role="status" className="flex min-h-svh items-center justify-center bg-background p-6 text-foreground"><div className="flex items-center gap-3 text-sm font-medium"><Coffee aria-hidden="true" className="size-5 text-primary" />Đang tải AFTER FOUR…</div></main>
}

export { PageLoading }
