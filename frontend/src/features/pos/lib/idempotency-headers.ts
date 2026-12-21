type IdempotencyOptions = {
  idempotencyKey: string
}

function idempotencyHeaders(options: IdempotencyOptions) {
  return { "Idempotency-Key": options.idempotencyKey }
}

export { idempotencyHeaders }
