import { createContext, useContext } from "react"

type RefreshHandler = () => Promise<void>
type RefreshContext = {
  register: (handler: RefreshHandler) => () => void
  refresh: () => Promise<void>
  refreshing: boolean
  error: boolean
}

const PosRefreshContext = createContext<RefreshContext | null>(null)

function usePosRefresh() {
  const value = useContext(PosRefreshContext)
  if (!value) throw new Error("Không thể khởi tạo chức năng làm mới POS.")
  return value
}

export { PosRefreshContext, usePosRefresh }
export type { RefreshHandler }
