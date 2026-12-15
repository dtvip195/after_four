import {
  apiErrorMessages,
  fieldErrorMessages,
  messages,
} from "./generated/messages.vi"

const fallbackApiErrorMessage = messages.common.errors.unknown_error
const vietnameseCharacterPattern = /[À-ỹĐđ]/u

function isVietnameseUserMessage(value: unknown): value is string {
  return typeof value === "string" && vietnameseCharacterPattern.test(value)
}

function apiErrorMessage(code: unknown, candidate: unknown): string {
  if (isVietnameseUserMessage(candidate)) return candidate
  if (typeof code === "string" && apiErrorMessages[code]) return apiErrorMessages[code]
  return fallbackApiErrorMessage
}

function fieldErrorMessage(code: unknown, candidate: unknown): string {
  if (isVietnameseUserMessage(candidate)) return candidate
  if (typeof code === "string" && fieldErrorMessages[code]) return fieldErrorMessages[code]
  return fieldErrorMessages.invalid
}

export {
  apiErrorMessage,
  apiErrorMessages,
  fallbackApiErrorMessage,
  fieldErrorMessage,
  fieldErrorMessages,
  isVietnameseUserMessage,
}
