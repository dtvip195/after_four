/** Serializes work per order while allowing different orders to progress independently. */
class OrderTaskQueues {
  private readonly tails = new Map<string, Promise<void>>()
  private generation = 0

  invalidate() {
    this.generation += 1
    this.tails.clear()
  }

  enqueue<T>(orderId: string, task: (isCurrent: () => boolean) => Promise<T>): Promise<T> {
    const generation = this.generation
    const previous = this.tails.get(orderId) ?? Promise.resolve()
    const current = () => generation === this.generation
    const result = previous.then(() => {
      if (!current()) throw new Error("Phạm vi thao tác đã thay đổi.")
      return task(current)
    })
    const tail = result.then(() => undefined, () => undefined)
    this.tails.set(orderId, tail)
    void tail.then(() => {
      if (this.tails.get(orderId) === tail) this.tails.delete(orderId)
    })
    return result
  }
}

export { OrderTaskQueues }
