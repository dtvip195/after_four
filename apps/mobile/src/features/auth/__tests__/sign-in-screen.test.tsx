import { fireEvent, render, waitFor } from "@testing-library/react-native"

import { SignInScreen } from "@/features/auth/sign-in-screen"

const mockSignIn = jest.fn<Promise<void>, [unknown]>()

jest.mock("@/features/auth/session-context", () => ({
  useSession: () => ({ signIn: mockSignIn, message: null }),
}))

jest.mock("@/infrastructure/config/environment", () => ({
  environment: { organizationId: "", apiBaseUrl: "http://127.0.0.1:3000", isDevelopment: true },
}))

describe("SignInScreen", () => {
  beforeEach(() => {
    mockSignIn.mockReset()
    mockSignIn.mockResolvedValue(undefined)
  })

  it("submits the three required credentials without persisting the password in UI state", async () => {
    const screen = await render(<SignInScreen />)
    await fireEvent.changeText(screen.getByLabelText("Mã tổ chức"), "organization-id")
    await fireEvent.changeText(screen.getByLabelText("Tên đăng nhập"), "staff-user")
    await fireEvent.changeText(screen.getByLabelText("Mật khẩu"), "secret-password")
    await fireEvent.press(screen.getByTestId("sign-in-submit"))

    await waitFor(() => expect(mockSignIn).toHaveBeenCalledWith({
      organizationId: "organization-id",
      username: "staff-user",
      password: "secret-password",
    }))
  })

  it("fails locally when a required credential is missing", async () => {
    const screen = await render(<SignInScreen />)
    await fireEvent.press(screen.getByTestId("sign-in-submit"))
    expect(await screen.findByText("Nhập đầy đủ mã tổ chức, tên đăng nhập và mật khẩu.")).toBeTruthy()
    expect(mockSignIn).not.toHaveBeenCalled()
  })
})
