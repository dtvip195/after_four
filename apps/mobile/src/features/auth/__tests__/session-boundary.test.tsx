import { render } from "@testing-library/react-native"

import { SessionBoundary } from "@/app/_layout"

const mockBranchProvider = jest.fn(({ children }: { children: React.ReactNode }) => children)

jest.mock("@/features/auth/session-context", () => ({
  useSession: () => ({
    phase: "locked",
    session: { username: "staff" },
    message: null,
    unlock: jest.fn(),
    signOut: jest.fn(),
  }),
}))

jest.mock("@/features/branch/branch-context", () => ({
  BranchProvider: (props: { children: React.ReactNode }) => mockBranchProvider(props),
  useBranch: () => ({ branch: null, loading: false, error: null }),
}))

describe("SessionBoundary", () => {
  it("does not mount Branch-scoped protected navigation while the Session is locked", async () => {
    const screen = await render(<SessionBoundary />)

    expect(screen.getByTestId("lock-screen")).toBeTruthy()
    expect(mockBranchProvider).not.toHaveBeenCalled()
  })
})
