type AuthSession = {
  userId: string
  organizationId: string
}

type SignInInput = {
  organizationId: string
  username: string
  password: string
}

export type { AuthSession, SignInInput }
