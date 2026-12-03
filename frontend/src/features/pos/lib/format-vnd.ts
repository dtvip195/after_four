const vndNumberFormatter = new Intl.NumberFormat("vi-VN", {
  maximumFractionDigits: 0,
})

function formatVnd(amount: string | number) {
  if (typeof amount === "number") {
    if (!Number.isSafeInteger(amount) || amount < 0) throw new Error("Invalid safe demo VND amount")
    return `${vndNumberFormatter.format(amount)} ₫`
  }
  if (!/^[1-9]\d*$/.test(amount)) throw new Error("Invalid canonical VND amount")
  return `${vndNumberFormatter.format(BigInt(amount))} ₫`
}

export { formatVnd }
