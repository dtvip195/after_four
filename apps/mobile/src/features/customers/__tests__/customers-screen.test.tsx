import { fireEvent, render, waitFor } from "@testing-library/react-native"

import { CustomersScreen } from "@/features/customers/customers-screen"
import { registerCustomer, searchCustomers } from "@/features/customers/customer-api"

const mockExecuteCommand = jest.fn()

jest.mock("@/features/branch/branch-context", () => ({
  useBranch: () => ({ branch: { id: "branch-1" }, hasCapability: () => true }),
}))
jest.mock("@/hooks/use-command-executor", () => ({ useCommandExecutor: () => mockExecuteCommand }))
jest.mock("@/features/customers/customer-api", () => ({
  registerCustomer: jest.fn(),
  searchCustomers: jest.fn(),
}))

describe("CustomersScreen validation", () => {
  beforeEach(() => {
    mockExecuteCommand.mockReset()
    jest.mocked(registerCustomer).mockReset()
    jest.mocked(searchCustomers).mockReset()
  })

  it("reports an empty search locally without calling the API", async () => {
    const screen = await render(<CustomersScreen />)

    await fireEvent.press(screen.getByText("Tìm kiếm"))

    expect(await screen.findByText("Thông tin này là bắt buộc.")).toBeTruthy()
    expect(searchCustomers).not.toHaveBeenCalled()
  })

  it("reports invalid registration fields locally without dispatching a command", async () => {
    const screen = await render(<CustomersScreen />)
    await fireEvent.changeText(screen.getByLabelText("Tên hiển thị"), "Khách thử")
    await fireEvent.changeText(screen.getByLabelText("Số điện thoại"), "123")

    await fireEvent.press(screen.getByText("Đăng ký"))

    expect(await screen.findByText("Số điện thoại không hợp lệ.")).toBeTruthy()
    expect(mockExecuteCommand).not.toHaveBeenCalled()
    expect(registerCustomer).not.toHaveBeenCalled()
  })

  it("clears the phone error after correction and submits valid local input", async () => {
    mockExecuteCommand.mockImplementation(async (execution: { dispatch: (context: unknown) => Promise<unknown> }) =>
      execution.dispatch({ idempotencyKey: "command-1" }))
    jest.mocked(registerCustomer).mockResolvedValue({
      id: "customer-1",
      displayName: "Khách thử",
      phoneMasked: "******4321",
      lifecycleStatus: "active",
      contactVerificationState: "unverified",
      preferredLanguage: "vi",
      version: 1,
    })
    const screen = await render(<CustomersScreen />)
    await fireEvent.changeText(screen.getByLabelText("Tên hiển thị"), "Khách thử")
    await fireEvent.changeText(screen.getByLabelText("Số điện thoại"), "123")
    await fireEvent.press(screen.getByText("Đăng ký"))
    expect(await screen.findByText("Số điện thoại không hợp lệ.")).toBeTruthy()

    await fireEvent.changeText(screen.getByLabelText("Số điện thoại"), "0987654321")
    expect(screen.queryByText("Số điện thoại không hợp lệ.")).toBeNull()
    await fireEvent.press(screen.getByText("Đăng ký"))

    await waitFor(() => expect(registerCustomer).toHaveBeenCalledWith(
      "branch-1",
      { displayName: "Khách thử", phone: "0987654321" },
      { idempotencyKey: "command-1" },
    ))
  })
})
