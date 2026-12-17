class OperationEpoch {
  private value = 0

  begin() {
    this.value += 1
    return this.value
  }

  invalidate() {
    this.value += 1
  }

  isCurrent(candidate: number) {
    return candidate === this.value
  }
}

export { OperationEpoch }
