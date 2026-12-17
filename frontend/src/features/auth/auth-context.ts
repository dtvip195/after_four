import { createContext, useContext } from "react"

import type { AuthSession, SignInInput } from "@/features/auth/types/auth"

type AuthContextValue = {
  session: AuthSession | null
  loading: boolean
  commandReady: boolean
  signIn: (input: SignInInput) => Promise<AuthSession>
  signOut: () => Promise<void>
}

const AuthContext = createContext<AuthContextValue | null>(null)

function useAuth() {
  const value = useContext(AuthContext)
  if (!value) throw new Error("useAuth must be used within AuthProvider")
  return value
}

export { AuthContext, useAuth }
export type { AuthContextValue }
