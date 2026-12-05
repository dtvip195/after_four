import { record, string } from "@/lib/contract-decoder"

import type { Money } from "@/features/pos/types/operations"

function decodeMoney(value: unknown): Money {
  const item = record(value)
  return { amount: string(item.amount), currency: string(item.currency) }
}

export { decodeMoney }
