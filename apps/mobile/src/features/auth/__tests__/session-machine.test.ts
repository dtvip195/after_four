import { initialSessionState, sessionReducer } from "@/features/auth/session-machine"

const session = {
  id: "11111111-1111-4111-8111-111111111111",
  userId: "22222222-2222-4222-8222-222222222222",
  brandId: "33333333-3333-4333-8333-333333333333",
  branchId: null,
  workforceBranchMembershipId: null,
  username: "staff",
  token: `11111111-1111-4111-8111-111111111111.${"a".repeat(43)}`,
  idleExpiresAt: "2026-12-14T12:30:00.000Z",
  absoluteExpiresAt: "2026-12-15T00:00:00.000Z",
}

describe("sessionReducer", () => {
  it("locks a server-validated session restored after a cold start", () => {
    expect(sessionReducer(initialSessionState, { type: "RESTORED", session })).toStrictEqual({
      phase: "locked",
      session,
      message: null,
    })
  })

  it("locks an authenticated session without discarding the credential", () => {
    const authenticated = sessionReducer(initialSessionState, { type: "AUTHENTICATED", session })
    expect(sessionReducer(authenticated, { type: "LOCK" })).toStrictEqual({
      phase: "locked",
      session,
      message: null,
    })
  })

  it("cannot create a locked state without a session", () => {
    expect(sessionReducer({ ...initialSessionState, phase: "signed_out" }, { type: "LOCK" }).phase).toBe("signed_out")
  })

  it("clears session evidence on sign out", () => {
    const authenticated = sessionReducer(initialSessionState, { type: "AUTHENTICATED", session })
    expect(sessionReducer(authenticated, { type: "SIGNED_OUT", message: "revoked" })).toStrictEqual({
      phase: "signed_out",
      session: null,
      message: "revoked",
    })
  })
})
