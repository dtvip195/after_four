import { PlatformApiError } from "@/lib/representation"

function ownerErrorMessage(value: unknown, fallback: string) {
  return value instanceof PlatformApiError ? value.message : fallback
}

export { ownerErrorMessage }
