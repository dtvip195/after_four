import type { Money } from "@after-four/contracts"

import { record, string } from "@/infrastructure/api/contract-decoder"

function decodeMoney(value: unknown): Money {
  const item = record(value)
  return { amount: string(item.amount), currency: string(item.currency) }
}

export { decodeMoney }
