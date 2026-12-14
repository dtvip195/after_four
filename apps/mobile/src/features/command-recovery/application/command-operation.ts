const commandOperations = [
  "order.create",
  "order.item.add",
  "order.item.quantity.change",
  "order.item.remove",
  "order.reprice",
  "order.confirm",
  "payment.cash.confirm",
  "order.cancellation.request",
  "cash.session.open",
  "cash.session.count",
  "preparation.item.start",
  "preparation.item.complete",
  "preparation.ticket.complete",
  "preparation.handoff.ready",
  "preparation.handoff.complete",
  "catalog.availability.change",
  "customer.register",
  "print_job.create",
  "print_job.reprint.create",
  "print_job.submit_to_system_dialog",
  "print_job.failed",
  "print_job.unknown",
  "print_job.interrupted.mark_unknown",
] as const

const canonicalUuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i

type CommandOperation = typeof commandOperations[number]

type BranchTarget = { kind: "branch"; branchId: string }
type OrderTarget = { kind: "order"; orderId: string }
type OrderItemTarget = { kind: "order_item"; orderId: string; itemId: string }
type PreparationItemTarget = { kind: "preparation_item"; ticketId: string; itemId: string }
type PreparationTicketTarget = { kind: "preparation_ticket"; ticketId: string }
type PreparationHandoffTarget = { kind: "preparation_handoff"; handoffId: string }
type VariantTarget = { kind: "variant"; variantId: string }
type CashSessionTarget = { kind: "cash_session"; cashSessionId: string }
type CustomerRegistrationTarget = { kind: "customer_registration"; branchId: string }
type PrintSourceTarget = {
  kind: "print_source"
  sourceKind: "customer_receipt" | "preparation_ticket"
  sourceId: string
  originalPrintJobId?: string
}
type PrintJobTarget = { kind: "print_job"; printJobId: string }
type LegacyCommandTarget = { kind: "legacy"; reference: string }

type CommandTarget =
  | BranchTarget
  | OrderTarget
  | OrderItemTarget
  | PreparationItemTarget
  | PreparationTicketTarget
  | PreparationHandoffTarget
  | VariantTarget
  | CashSessionTarget
  | CustomerRegistrationTarget
  | PrintSourceTarget
  | PrintJobTarget
  | LegacyCommandTarget

type TargetKind = Exclude<CommandTarget["kind"], "legacy">

type CommandTargetByOperation = {
  "order.create": BranchTarget
  "order.item.add": OrderTarget
  "order.item.quantity.change": OrderItemTarget
  "order.item.remove": OrderItemTarget
  "order.reprice": OrderTarget
  "order.confirm": OrderTarget
  "payment.cash.confirm": OrderTarget
  "order.cancellation.request": OrderTarget
  "cash.session.open": BranchTarget
  "cash.session.count": CashSessionTarget
  "preparation.item.start": PreparationItemTarget
  "preparation.item.complete": PreparationItemTarget
  "preparation.ticket.complete": PreparationTicketTarget
  "preparation.handoff.ready": PreparationTicketTarget
  "preparation.handoff.complete": PreparationHandoffTarget
  "catalog.availability.change": VariantTarget
  "customer.register": CustomerRegistrationTarget
  "print_job.create": PrintSourceTarget
  "print_job.reprint.create": PrintSourceTarget
  "print_job.submit_to_system_dialog": PrintJobTarget
  "print_job.failed": PrintJobTarget
  "print_job.unknown": PrintJobTarget
  "print_job.interrupted.mark_unknown": PrintJobTarget
}

type OperationDefinition = {
  label: string
  targetKind: TargetKind
  definitiveNoCommitCodes: ReadonlySet<string>
}

const commonPreMutationCodes = ["authentication_required", "forbidden", "invalid_request"]
const definitions = {
  "order.create": definition("Tạo đơn nháp", "branch", ["resource_not_found"]),
  "order.item.add": definition("Thêm món vào đơn", "order", ["resource_not_found", "order_not_editable", "price_version_conflict", "product_unavailable", "concurrent_modification", "invalid_quantity", "invalid_note"]),
  "order.item.quantity.change": definition("Đổi số lượng món", "order_item", ["resource_not_found", "order_not_editable", "order_item_not_found", "price_version_conflict", "product_unavailable", "concurrent_modification", "invalid_quantity"]),
  "order.item.remove": definition("Xóa món khỏi đơn", "order_item", ["resource_not_found", "order_not_editable", "order_item_not_found", "concurrent_modification"]),
  "order.reprice": definition("Định giá lại đơn", "order", ["resource_not_found", "order_not_editable", "price_version_conflict", "product_unavailable", "concurrent_modification"]),
  "order.confirm": definition("Xác nhận đơn", "order", ["resource_not_found", "empty_order", "price_version_conflict", "product_unavailable", "payment_target_conflict", "concurrent_modification"]),
  "payment.cash.confirm": definition("Xác nhận thanh toán tiền mặt", "order", ["resource_not_found", "order_not_payable", "payment_already_fully_settled"]),
  "order.cancellation.request": definition("Yêu cầu hủy đơn", "order", ["resource_not_found", "reason_required"]),
  "cash.session.open": definition("Mở ca tiền mặt", "branch", ["resource_not_found", "cash_session_already_active", "cash_amount_invalid", "cash_variance_reason_required", "concurrent_modification"]),
  "cash.session.count": definition("Kiểm đếm ca tiền mặt", "cash_session", ["resource_not_found", "cash_session_required", "cash_amount_invalid", "cash_count_not_allowed", "cash_count_invalid", "cash_variance_reason_required", "cash_disposition_required", "concurrent_modification"]),
  "preparation.item.start": definition("Bắt đầu pha chế món", "preparation_item", ["resource_not_found", "invalid_state_transition", "concurrent_modification"]),
  "preparation.item.complete": definition("Hoàn tất pha chế món", "preparation_item", ["resource_not_found", "invalid_state_transition", "concurrent_modification"]),
  "preparation.ticket.complete": definition("Hoàn tất phiếu pha chế", "preparation_ticket", ["resource_not_found", "invalid_state_transition", "preparation_items_incomplete", "concurrent_modification"]),
  "preparation.handoff.ready": definition("Xác nhận đơn sẵn sàng", "preparation_ticket", ["resource_not_found", "invalid_state_transition", "preparation_items_incomplete"]),
  "preparation.handoff.complete": definition("Xác nhận đã bàn giao", "preparation_handoff", ["resource_not_found", "invalid_state_transition", "concurrent_modification"]),
  "catalog.availability.change": definition("Cập nhật khả dụng món", "variant", ["resource_not_found", "concurrent_modification"]),
  "customer.register": definition("Đăng ký khách hàng", "customer_registration", ["resource_not_found", "invalid_mobile_number", "customer_phone_unavailable"]),
  "print_job.create": definition("Tạo lệnh in", "print_source", ["resource_not_found", "document_not_printable"]),
  "print_job.reprint.create": definition("Tạo lần in lại", "print_source", ["resource_not_found", "document_not_printable"]),
  "print_job.submit_to_system_dialog": definition("Gửi lệnh tới hộp thoại in", "print_job", ["resource_not_found", "concurrent_modification", "invalid_state_transition"]),
  "print_job.failed": definition("Ghi nhận lỗi in", "print_job", ["resource_not_found", "concurrent_modification", "invalid_state_transition"]),
  "print_job.unknown": definition("Ghi nhận kết quả in chưa xác định", "print_job", ["resource_not_found", "concurrent_modification", "invalid_state_transition"]),
  "print_job.interrupted.mark_unknown": definition("Đối chiếu lần in bị gián đoạn", "print_job", ["resource_not_found", "concurrent_modification", "invalid_state_transition"]),
} satisfies Record<CommandOperation, OperationDefinition>

const targetKeys = {
  "order.create": ["kind", "branchId"],
  "order.item.add": ["kind", "orderId"],
  "order.item.quantity.change": ["kind", "orderId", "itemId"],
  "order.item.remove": ["kind", "orderId", "itemId"],
  "order.reprice": ["kind", "orderId"],
  "order.confirm": ["kind", "orderId"],
  "payment.cash.confirm": ["kind", "orderId"],
  "order.cancellation.request": ["kind", "orderId"],
  "cash.session.open": ["kind", "branchId"],
  "cash.session.count": ["kind", "cashSessionId"],
  "preparation.item.start": ["kind", "ticketId", "itemId"],
  "preparation.item.complete": ["kind", "ticketId", "itemId"],
  "preparation.ticket.complete": ["kind", "ticketId"],
  "preparation.handoff.ready": ["kind", "ticketId"],
  "preparation.handoff.complete": ["kind", "handoffId"],
  "catalog.availability.change": ["kind", "variantId"],
  "customer.register": ["kind", "branchId"],
  "print_job.create": ["kind", "sourceKind", "sourceId"],
  "print_job.reprint.create": ["kind", "sourceKind", "sourceId", "originalPrintJobId"],
  "print_job.submit_to_system_dialog": ["kind", "printJobId"],
  "print_job.failed": ["kind", "printJobId"],
  "print_job.unknown": ["kind", "printJobId"],
  "print_job.interrupted.mark_unknown": ["kind", "printJobId"],
} satisfies Record<CommandOperation, readonly string[]>

function definition(label: string, targetKind: TargetKind, codes: string[]): OperationDefinition {
  return { label, targetKind, definitiveNoCommitCodes: new Set([...commonPreMutationCodes, ...codes]) }
}

function isCommandOperation(value: unknown): value is CommandOperation {
  return typeof value === "string" && (commandOperations as readonly string[]).includes(value)
}

function validateCommandTarget(operation: CommandOperation, target: CommandTarget) {
  if (definitions[operation].targetKind !== target.kind) throw new TypeError("Command target does not match operation")
  const actualKeys = Object.keys(target).sort()
  const expectedKeys = [...targetKeys[operation]].sort()
  if (actualKeys.length !== expectedKeys.length || actualKeys.some((key, index) => key !== expectedKeys[index])) {
    throw new TypeError("Command target shape does not match operation")
  }
  const values = Object.entries(target).filter(([key]) => key !== "kind").map(([, value]) => value)
  if (values.some((value) => typeof value !== "string" || value.length === 0)) {
    throw new TypeError("Command target references must be non-empty strings")
  }
  if (target.kind === "print_source" &&
      target.sourceKind !== "customer_receipt" && target.sourceKind !== "preparation_ticket") {
    throw new TypeError("Print source kind is invalid")
  }
  if (target.kind === "print_source" &&
      (!isCanonicalUuid(target.sourceId) ||
        (target.originalPrintJobId !== undefined && !isCanonicalUuid(target.originalPrintJobId)))) {
    throw new TypeError("Print source references must be canonical UUIDs")
  }
}

function isCanonicalUuid(value: string) { return canonicalUuidPattern.test(value) }

function isReconciliationTargetSafe(target: CommandTarget) {
  switch (target.kind) {
    case "legacy": return false
    case "branch": return isCanonicalUuid(target.branchId)
    case "order": return isCanonicalUuid(target.orderId)
    case "order_item": return isCanonicalUuid(target.orderId) && isCanonicalUuid(target.itemId)
    case "cash_session": return isCanonicalUuid(target.cashSessionId)
    case "preparation_item": return isCanonicalUuid(target.ticketId) && isCanonicalUuid(target.itemId)
    case "preparation_ticket": return isCanonicalUuid(target.ticketId)
    case "preparation_handoff": return isCanonicalUuid(target.handoffId)
    case "variant": return isCanonicalUuid(target.variantId)
    case "customer_registration": return isCanonicalUuid(target.branchId)
    case "print_source": return isCanonicalUuid(target.sourceId) &&
      (target.originalPrintJobId === undefined || isCanonicalUuid(target.originalPrintJobId))
    case "print_job": return isCanonicalUuid(target.printJobId)
  }
}

function parseCommandTarget(operation: CommandOperation, value: unknown): CommandTarget {
  if (!value || typeof value !== "object" || Array.isArray(value)) throw new TypeError("Command target is invalid")
  if ((value as { kind?: unknown }).kind === "legacy") {
    const keys = Object.keys(value).sort()
    const reference = (value as { reference?: unknown }).reference
    if (keys.length !== 2 || keys[0] !== "kind" || keys[1] !== "reference" ||
        typeof reference !== "string" || reference.length === 0) {
      throw new TypeError("Legacy command target is invalid")
    }
    return { kind: "legacy", reference }
  }
  const target = value as CommandTarget
  validateCommandTarget(operation, target as Exclude<CommandTarget, LegacyCommandTarget>)
  return target
}

export {
  commandOperations,
  definitions as commandOperationDefinitions,
  isCanonicalUuid,
  isCommandOperation,
  isReconciliationTargetSafe,
  parseCommandTarget,
  validateCommandTarget,
}
export type { CommandOperation, CommandTarget, CommandTargetByOperation, LegacyCommandTarget, OperationDefinition, TargetKind }
