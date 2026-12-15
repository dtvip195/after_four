import { useEffect } from "react"
import { act, render, waitFor } from "@testing-library/react-native"
import { AppState, Text } from "react-native"

import { SessionProvider, idleLockMilliseconds, useSession, type SessionContextValue } from "@/features/auth/session-context"
import { ApiError, SecureStorageUnavailableError } from "@/infrastructure/api/errors"
import {
  createMobileSession,
  hydrateMobileSession,
  revokeMobileSession,
} from "@/infrastructure/auth/mobile-session-api"
import {
  clearStoredSession,
  readStoredSession,
  writeStoredSession,
} from "@/infrastructure/auth/secure-session-store"

jest.mock("@/infrastructure/api/api-client", () => ({ configureApiAuthentication: jest.fn() }))
jest.mock("@/infrastructure/auth/mobile-session-api", () => ({
  createMobileSession: jest.fn(),
  hydrateMobileSession: jest.fn(),
  revokeMobileSession: jest.fn(),
}))
jest.mock("@/infrastructure/auth/secure-session-store", () => ({
  clearStoredSession: jest.fn(),
  readStoredSession: jest.fn(),
  writeStoredSession: jest.fn(),
}))

const stored = {
  id: "11111111-1111-4111-8111-111111111111",
  userId: "22222222-2222-4222-8222-222222222222",
  brandId: "33333333-3333-4333-8333-333333333333",
  branchId: null,
  workforceBranchMembershipId: null,
  username: "staff",
  token: `11111111-1111-4111-8111-111111111111.${"a".repeat(43)}`,
  idleExpiresAt: "2099-12-14T12:30:00.000Z",
  absoluteExpiresAt: "2099-12-15T00:00:00.000Z",
}

const issued = {
  ...stored,
  token: `11111111-1111-4111-8111-111111111111.${"b".repeat(43)}`,
}

function Probe({ capture }: { capture: (session: SessionContextValue) => void }) {
  const session = useSession()
  useEffect(() => { capture(session) }, [capture, session])
  return <Text testID="phase">{session.phase}</Text>
}

function mocked<T extends (...args: never[]) => unknown>(value: T) {
  return value as jest.MockedFunction<T>
}

async function renderSessionProvider() {
  let current: SessionContextValue | null = null
  const capture = (session: SessionContextValue) => { current = session }
  const screen = await render(<SessionProvider><Probe capture={capture} /></SessionProvider>)
  return {
    screen,
    session: () => {
      if (!current) throw new Error("Session context has not rendered")
      return current
    },
  }
}

describe("SessionProvider lifecycle", () => {
  beforeEach(() => {
    mocked(readStoredSession).mockReset().mockResolvedValue(null)
    mocked(clearStoredSession).mockReset().mockResolvedValue(undefined)
    mocked(writeStoredSession).mockReset().mockResolvedValue(undefined)
    mocked(hydrateMobileSession).mockReset().mockResolvedValue(stored)
    mocked(createMobileSession).mockReset().mockResolvedValue(issued)
    mocked(revokeMobileSession).mockReset().mockResolvedValue(undefined)
  })

  it("restores a server-validated cold-start session as locked", async () => {
    mocked(readStoredSession).mockResolvedValue(stored)
    const { screen: view } = await renderSessionProvider()

    await waitFor(() => expect(view.getByTestId("phase").props.children).toBe("locked"))
    expect(hydrateMobileSession).toHaveBeenCalledWith(stored.token)
  })

  it("fresh sign-in authenticates while a later process restoration still locks", async () => {
    const { screen: view, session } = await renderSessionProvider()
    await waitFor(() => expect(view.getByTestId("phase").props.children).toBe("signed_out"))

    await act(async () => { await session().signIn({ brandId: stored.brandId, username: stored.username, password: "secret" }) })
    expect(view.getByTestId("phase").props.children).toBe("authenticated")
    expect(writeStoredSession).toHaveBeenCalledWith({ ...issued, username: stored.username })
  })

  it("fails closed when SecureStore cannot be read", async () => {
    mocked(readStoredSession).mockRejectedValue(new SecureStorageUnavailableError())
    const { screen: view } = await renderSessionProvider()

    await waitFor(() => expect(view.getByTestId("phase").props.children).toBe("unavailable"))
  })

  it("clears a locally expired or server-revoked session", async () => {
    mocked(readStoredSession).mockResolvedValueOnce({ ...stored, absoluteExpiresAt: "2000-01-01T00:00:00.000Z" })
    const { screen: expired } = await renderSessionProvider()
    await waitFor(() => expect(expired.getByTestId("phase").props.children).toBe("signed_out"))
    expect(clearStoredSession).toHaveBeenCalled()
    await expired.unmount()

    mocked(readStoredSession).mockResolvedValue(stored)
    mocked(hydrateMobileSession).mockRejectedValue(new ApiError(401, {}))
    const { screen: revoked } = await renderSessionProvider()
    await waitFor(() => expect(revoked.getByTestId("phase").props.children).toBe("signed_out"))
  })

  it("keeps the locked session on reauthentication failure and unlocks after successful rotation", async () => {
    mocked(readStoredSession).mockResolvedValue(stored)
    const { screen: view, session } = await renderSessionProvider()
    await waitFor(() => expect(view.getByTestId("phase").props.children).toBe("locked"))

    mocked(createMobileSession).mockRejectedValueOnce(new ApiError(401, {}))
    await expect(session().unlock("wrong")).rejects.toBeInstanceOf(ApiError)
    expect(view.getByTestId("phase").props.children).toBe("locked")

    await act(async () => { await session().unlock("correct") })
    expect(view.getByTestId("phase").props.children).toBe("authenticated")
    expect(revokeMobileSession).toHaveBeenCalledWith(stored.token)
    expect(writeStoredSession).toHaveBeenCalledWith({ ...issued, username: stored.username })
  })

  it("locks after in-process inactivity and after a long background interval, but not a short one", async () => {
    jest.useFakeTimers()
    let now = 10_000
    jest.spyOn(Date, "now").mockImplementation(() => now)
    let appStateChange: ((state: "active" | "background") => void) | null = null
    jest.spyOn(AppState, "addEventListener").mockImplementation((_type, listener) => {
      appStateChange = listener as (state: "active" | "background") => void
      return { remove: jest.fn() }
    })
    const { screen: view, session } = await renderSessionProvider()
    await act(async () => { await Promise.resolve() })
    await act(async () => { await session().signIn({ brandId: stored.brandId, username: stored.username, password: "secret" }) })

    await act(async () => {
      now += idleLockMilliseconds + 1
      jest.advanceTimersByTime(idleLockMilliseconds + 10_000)
      await Promise.resolve()
    })
    expect(view.getByTestId("phase").props.children).toBe("locked")

    await act(async () => { await session().unlock("correct") })
    await act(async () => { appStateChange?.("background") })
    now += idleLockMilliseconds - 1
    await act(async () => { appStateChange?.("active") })
    expect(view.getByTestId("phase").props.children).toBe("authenticated")
    expect(session().resumeSequence).toBe(1)

    await act(async () => { appStateChange?.("background") })
    now += idleLockMilliseconds
    await act(async () => { appStateChange?.("active") })
    expect(view.getByTestId("phase").props.children).toBe("locked")
    expect(session().resumeSequence).toBe(1)
    jest.useRealTimers()
  })
})
