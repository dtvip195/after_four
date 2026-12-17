import { fireEvent, render, waitFor } from "@testing-library/react-native"
import type { PrintJob } from "@after-four/contracts"

import { PrintJobsScreen } from "@/features/printing/print-jobs-screen"
import { createPrintJob, readPrintJobs, recordPrintEvent } from "@/features/operations/frontline-api"

const mockExecuteCommand = jest.fn(async (execution: { dispatch: (key: string) => Promise<unknown> }) => execution.dispatch("stable-key"))

jest.mock("expo-print", () => ({ printAsync: jest.fn() }))
jest.mock("@/features/branch/branch-context", () => ({
  useBranch: () => ({ branch: { id: "branch-1" }, hasCapability: () => true }),
}))
jest.mock("@/hooks/use-command-executor", () => ({ useCommandExecutor: () => mockExecuteCommand }))
jest.mock("@/features/operations/frontline-api", () => ({
  createPrintJob: jest.fn(),
  readPrintJobs: jest.fn(),
  recordPrintEvent: jest.fn(),
}))

const submitted: PrintJob = {
  id: "job-1",
  version: 1,
  branchId: "branch-1",
  originalPrintJobId: null,
  sourceKind: "customer_receipt",
  sourceId: "order-1",
  sourceNumber: "AF-001",
  intendedDestination: "receipt_counter",
  document: {},
  documentFingerprint: "fingerprint",
  reprintReason: null,
  status: "submitted_to_browser",
  latestReason: null,
  requestedAt: "2026-12-14T00:00:00Z",
  submittedAt: "2026-12-14T00:01:00Z",
  completedAt: null,
}

describe("PrintJobsScreen interrupted submission recovery", () => {
  beforeEach(() => {
    mockExecuteCommand.mockClear()
    jest.mocked(readPrintJobs).mockReset().mockResolvedValue([submitted])
    jest.mocked(recordPrintEvent).mockReset().mockImplementation(async (_branch, job, status, reason) => ({
      ...job,
      version: job.version + 1,
      status,
      latestReason: reason,
    }))
    jest.mocked(createPrintJob).mockReset()
  })

  it("reports a malformed source UUID locally without creating a command", async () => {
    const screen = await render(<PrintJobsScreen />)
    await fireEvent.changeText(screen.getByLabelText("UUID nguồn"), "not-a-uuid")

    await fireEvent.press(screen.getByText("Tạo lệnh in"))

    expect(await screen.findByText("UUID nguồn không hợp lệ.")).toBeTruthy()
    expect(mockExecuteCommand).not.toHaveBeenCalled()
    expect(createPrintJob).not.toHaveBeenCalled()
  })

  it("restores submitted jobs and only offers an audited transition to unknown before reprint", async () => {
    const screen = await render(<PrintJobsScreen />)
    const recovery = await screen.findByText("Ghi nhận lần in bị gián đoạn")
    expect(screen.getByText("Biên nhận khách hàng · Quầy nhận biên nhận")).toBeTruthy()
    expect(screen.getByText("Đã gửi đến hộp thoại hệ thống")).toBeTruthy()
    expect(screen.queryByText("submitted_to_browser")).toBeNull()
    expect(screen.queryByText("Tạo lần in lại")).toBeNull()

    await fireEvent.press(recovery)

    await waitFor(() => expect(recordPrintEvent).toHaveBeenCalledWith(
      "branch-1",
      submitted,
      "unknown",
      "Ứng dụng không thể xác nhận kết quả sau khi hộp thoại in bị gián đoạn.",
      "stable-key",
    ))
    expect(mockExecuteCommand).toHaveBeenCalledWith(expect.objectContaining({
      operation: "print_job.interrupted.mark_unknown",
      target: { kind: "print_job", printJobId: "job-1" },
    }))
  })
})
