import { createContext, useContext } from "react"

type OwnerSession = { ownerIdentityId: string; ownerName?: string; brandId: string; selectedBranchId: string | null }
type OwnerAuthContextValue = { session: OwnerSession | null; loading: boolean; commandReady: boolean;
  signIn: (brandId: string, ownerId: string, password: string) => Promise<void>; signOut: () => Promise<void> }

const OwnerAuthContext = createContext<OwnerAuthContextValue | null>(null)
function useOwnerAuth() {
  const value = useContext(OwnerAuthContext)
  if (!value) throw new Error("useOwnerAuth must be used within OwnerAuthProvider")
  return value
}

export { OwnerAuthContext, useOwnerAuth }
export type { OwnerAuthContextValue, OwnerSession }
