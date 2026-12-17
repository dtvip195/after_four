import { Component } from "react"
import { AlertTriangle } from "lucide-react"

import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"

import type { ErrorInfo, ReactNode } from "react"

type Props = { children: ReactNode }
type State = { failed: boolean }

class ApplicationErrorBoundary extends Component<Props, State> {
  state: State = { failed: false }

  static getDerivedStateFromError(): State { return { failed: true } }

  componentDidCatch(_error: Error, _info: ErrorInfo) {
    // Keep sensitive server details out of the console; backend request IDs are rendered by API feedback.
  }

  render() {
    if (!this.state.failed) return this.props.children
    return <Card className="mx-auto mt-12 max-w-xl">
      <CardHeader><AlertTriangle className="size-6 text-destructive" /><CardTitle>Không thể hiển thị không gian làm việc</CardTitle><CardDescription>Một phản hồi hoặc trạng thái giao diện không hợp lệ đã bị chặn. Không có thao tác thành công nào được suy diễn.</CardDescription></CardHeader>
      <CardContent><Button onClick={() => window.location.reload()}>Tải lại từ trạng thái máy chủ</Button></CardContent>
    </Card>
  }
}

export { ApplicationErrorBoundary }
