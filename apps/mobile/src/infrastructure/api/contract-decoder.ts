import { ApiRepresentationError } from "@/infrastructure/api/errors"

type JsonRecord = Record<string, unknown>

function record(value: unknown): JsonRecord {
  if (typeof value !== "object" || value === null || Array.isArray(value)) {
    throw new ApiRepresentationError()
  }
  return value as JsonRecord
}

function array(value: unknown): unknown[] {
  if (!Array.isArray(value)) throw new ApiRepresentationError()
  return value
}

function string(value: unknown): string {
  if (typeof value !== "string") throw new ApiRepresentationError()
  return value
}

function optionalString(value: unknown): string | null {
  if (value === null) return null
  return string(value)
}

function integer(value: unknown): number {
  if (!Number.isInteger(value)) throw new ApiRepresentationError()
  return value as number
}

function boolean(value: unknown): boolean {
  if (typeof value !== "boolean") throw new ApiRepresentationError()
  return value
}

function oneOf<const Values extends readonly string[]>(value: unknown, allowed: Values): Values[number] {
  const candidate = string(value)
  if (!allowed.some((allowedValue) => allowedValue === candidate)) {
    throw new ApiRepresentationError()
  }
  return candidate as Values[number]
}

function envelope(value: unknown) {
  const root = record(value)
  return { data: root.data, meta: root.meta === undefined ? {} : record(root.meta) }
}

function resource(value: unknown, expectedType?: string) {
  const item = record(value)
  const type = string(item.type)
  if (expectedType && type !== expectedType) throw new ApiRepresentationError()
  return {
    type,
    id: string(item.id),
    version: item.version === undefined ? null : integer(item.version),
    attributes: record(item.attributes),
  }
}

function pageMeta(value: unknown) {
  const page = record(record(value).page)
  return {
    nextCursor: optionalString(page.next_cursor),
    hasMore: boolean(page.has_more),
  }
}

export { array, boolean, envelope, integer, oneOf, optionalString, pageMeta, record, resource, string }
export type { JsonRecord }
