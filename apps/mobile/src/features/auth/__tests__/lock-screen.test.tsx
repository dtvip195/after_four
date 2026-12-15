import { fireEvent, render } from "@testing-library/react-native"

import { LockScreen } from "@/features/auth/lock-screen"

const mockUnlock = jest.fn()
const mockSignOut = jest.fn()

jest.mock("@/features/auth/session-context", () => ({
  useSession: () => ({
    session: { username: "staff-user" },
    unlock: mockUnlock,
    signOut: mockSignOut,
  }),
}))

describe("LockScreen validation", () => {
  beforeEach(() => {
    mockUnlock.mockReset()
    mockSignOut.mockReset()
  })

  it("reports an empty password locally without attempting reauthentication", async () => {
    const screen = await render(<LockScreen />)

    await fireEvent.press(screen.getByText("Mở khóa"))

    expect((await screen.findAllByText("Thông tin này là bắt buộc.")).length).toBeGreaterThan(0)
    expect(mockUnlock).not.toHaveBeenCalled()
  })
})
