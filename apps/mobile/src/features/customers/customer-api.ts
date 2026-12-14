import { apiRequest } from "@/infrastructure/api/api-client"
import { array, envelope, integer, optionalString, record, resource, string } from "@/infrastructure/api/contract-decoder"
import type { CommandDispatchContext } from "@/features/command-recovery/application/command-intent"

type CustomerSummary = {
  id: string
  displayName: string
  phoneMasked: string | null
  lifecycleStatus: string
  contactVerificationState: string
  preferredLanguage: string
  version: number
}

function decodeCustomer(value: unknown): CustomerSummary {
  const item = record(value)
  return {
    id: string(item.id),
    displayName: string(item.display_name),
    phoneMasked: optionalString(item.phone_masked),
    lifecycleStatus: string(item.lifecycle_status),
    contactVerificationState: string(item.contact_verification_state),
    preferredLanguage: string(item.preferred_language),
    version: integer(item.version),
  }
}

async function searchCustomers(branchId: string, query: string) {
  const root = envelope(await apiRequest(`/api/v1/branches/${branchId}/customers?q=${encodeURIComponent(query)}`))
  return array(root.data).map(decodeCustomer)
}

async function registerCustomer(branchId: string, input: { displayName: string; phone: string }, command: CommandDispatchContext) {
  const item = resource(envelope(await apiRequest(`/api/v1/branches/${branchId}/customers`, {
    method: "POST",
    headers: { "Idempotency-Key": command.idempotencyKey },
    body: { data: { display_name: input.displayName, phone: input.phone, preferred_language: "vi" } },
    commandLifecycle: command.transportLifecycle,
  })).data, "customer")
  return decodeCustomer({ id: item.id, ...item.attributes })
}

export { decodeCustomer, registerCustomer, searchCustomers }
export type { CustomerSummary }
