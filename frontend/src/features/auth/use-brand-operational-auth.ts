import { AuthContext } from "@/features/auth/auth-context"
import { useOwnerAuth } from "@/features/owner-admin/owner-auth-context"
import { useContext } from "react"

function useBrandOperationalAuth() {
  // Owner routes intentionally do not mount the workforce provider.  Reading the
  // optional context keeps shared operational read models usable in the Owner
  // shell without creating a second authentication flow or a session probe.
  const workforce = useContext(AuthContext)
  const owner = useOwnerAuth()
  const authorityKind = workforce?.session ? "workforce" : owner.session ? "owner" : null

  return {
    authorityKind,
    session: workforce?.session ?? owner.session,
    loading: (workforce?.loading ?? false) || owner.loading,
    commandReady: authorityKind === "workforce" ? workforce?.commandReady ?? false :
      authorityKind === "owner" ? owner.commandReady : false,
    signOut: authorityKind === "owner" ? owner.signOut : workforce?.signOut ?? owner.signOut,
  } as const
}

export { useBrandOperationalAuth }
