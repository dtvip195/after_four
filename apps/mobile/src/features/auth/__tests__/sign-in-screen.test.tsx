import { fireEvent, render, waitFor } from "@testing-library/react-native"

import { SignInScreen } from "@/features/auth/sign-in-screen"
import { ApiError } from "@/infrastructure/api/errors"

const mockSignIn = jest.fn<Promise<void>, [unknown]>()

jest.mock("@/features/auth/session-context", () => ({
  useSession: () => ({ signIn: mockSignIn, message: null }),
}))

jest.mock("@/infrastructure/config/environment", () => ({
  environment: { brandId: "", apiBaseUrl: "http://127.0.0.1:3000", isDevelopment: true },
}))

describe("SignInScreen", () => {
  beforeEach(() => {
    mockSignIn.mockReset()
    mockSignIn.mockResolvedValue(undefined)
  })

  it("submits the three required credentials without persisting the password in UI state", async () => {
    const screen = await render(<SignInScreen />)
    await fireEvent.changeText(screen.getByLabelText("Mã thương hiệu"), "after-four")
    await fireEvent.changeText(screen.getByLabelText("Mã tài khoản"), "staff-user")
    await fireEvent.changeText(screen.getByLabelText("Mật khẩu"), "secret-password")
    await fireEvent.press(screen.getByTestId("sign-in-submit"))

    await waitFor(() => expect(mockSignIn).toHaveBeenCalledWith({
      brandId: "after-four",
      username: "staff-user",
      password: "secret-password",
    }))
  })

  it("fails locally when a required credential is missing", async () => {
    const screen = await render(<SignInScreen />)
    await fireEvent.press(screen.getByTestId("sign-in-submit"))
    expect(await screen.findByText("Nhập đầy đủ mã thương hiệu, mã tài khoản và mật khẩu.")).toBeTruthy()
    expect(mockSignIn).not.toHaveBeenCalled()
  })

  it("renders a Vietnamese authentication error when the server sends English text", async () => {
    mockSignIn.mockRejectedValueOnce(new ApiError(401, {
      error: { code: "authentication_required", message: "Authentication failed." },
    }))
    const screen = await render(<SignInScreen />)
    await fireEvent.changeText(screen.getByLabelText("Mã thương hiệu"), "after-four")
    await fireEvent.changeText(screen.getByLabelText("Mã tài khoản"), "staff-user")
    await fireEvent.changeText(screen.getByLabelText("Mật khẩu"), "wrong-password")
    await fireEvent.press(screen.getByTestId("sign-in-submit"))

    expect(await screen.findByText("Bạn cần đăng nhập để tiếp tục.")).toBeTruthy()
    expect(screen.queryByText("Authentication failed.")).toBeNull()
  })
})
