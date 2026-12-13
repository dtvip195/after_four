type AuthSession = {
  userId: string
  organizationId: string
}

type SignInInput = {
  organizationId: string
  username: string
  password: string
}

type PasskeySignInInput = {
  organizationId: string
  username: string
  branchId: string
}

export type { AuthSession, PasskeySignInInput, SignInInput }
