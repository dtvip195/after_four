import { useAuth } from "@/features/auth/auth-context"
import { useOwnerAuth } from "@/features/owner-admin/owner-auth-context"

function useBrandOperationalAuth() {
  const workforce = useAuth()
  const owner = useOwnerAuth()
  const authorityKind = workforce.session ? "workforce" : owner.session ? "owner" : null

  return {
    authorityKind,
    session: workforce.session ?? owner.session,
    loading: workforce.loading || owner.loading,
    commandReady: authorityKind === "workforce" ? workforce.commandReady :
      authorityKind === "owner" ? owner.commandReady : false,
    signOut: authorityKind === "owner" ? owner.signOut : workforce.signOut,
  } as const
}

export { useBrandOperationalAuth }
