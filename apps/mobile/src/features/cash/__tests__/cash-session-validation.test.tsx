import { fireEvent, render } from "@testing-library/react-native"

import { CashSessionScreen } from "@/features/cash/cash-session-screen"
import { countCashSession, openCashSession, readCashSession } from "@/features/cash/cash-api"

const mockExecuteCommand = jest.fn()

jest.mock("@/features/branch/branch-context", () => ({
  useBranch: () => ({ branch: { id: "branch-1" }, hasCapability: () => true }),
}))
jest.mock("@/hooks/use-command-executor", () => ({ useCommandExecutor: () => mockExecuteCommand }))
jest.mock("@/features/cash/cash-api", () => ({
  countCashSession: jest.fn(),
  openCashSession: jest.fn(),
  readCashSession: jest.fn(),
}))

describe("CashSessionScreen validation", () => {
  beforeEach(() => {
    mockExecuteCommand.mockReset()
    jest.mocked(countCashSession).mockReset()
    jest.mocked(openCashSession).mockReset()
    jest.mocked(readCashSession).mockReset().mockResolvedValue(null)
  })

  it("reports a missing amount locally without dispatching an API command", async () => {
    const screen = await render(<CashSessionScreen />)
    await screen.findByLabelText("Số tiền VND")

    await fireEvent.press(screen.getByRole("button", { name: "Mở ca" }))

    expect(await screen.findByText("Thông tin này là bắt buộc.")).toBeTruthy()
    expect(mockExecuteCommand).not.toHaveBeenCalled()
    expect(openCashSession).not.toHaveBeenCalled()
  })

  it("reports malformed VND locally without dispatching an API command", async () => {
    const screen = await render(<CashSessionScreen />)
    await screen.findByLabelText("Số tiền VND")
    await fireEvent.changeText(screen.getByLabelText("Số tiền VND"), "-1")

    await fireEvent.press(screen.getByRole("button", { name: "Mở ca" }))

    expect(await screen.findByText("Số tiền VND phải là số nguyên không âm.")).toBeTruthy()
    expect(mockExecuteCommand).not.toHaveBeenCalled()
  })
})
