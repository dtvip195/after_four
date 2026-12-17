import { expect, test } from "@playwright/test"

import {
  collectBranchMenuPages,
  type BranchMenuPage,
  type BranchMenuPageReader,
} from "../../src/features/catalog/catalog-api"
import type { CommercialMenuItem } from "../../src/features/catalog/types/catalog"

function item(index: number): CommercialMenuItem {
  return {
    branch_id: "branch-1",
    variant_id: `variant-${index}`,
    category: { id: "category", name: "Coffee" },
    product: { id: `product-${index}`, name: `Coffee ${index}` },
    variant_name: "Regular",
    sellable: true,
    accepted: true,
    rejection_reasons: [],
    price: {
      price_version_id: `price-${index}`,
      amount_minor: `${33_000 + index}`,
      currency_code: "VND",
      effective_from: "2026-12-03T00:00:00Z",
      resolved_at: "2026-12-03T00:00:00Z",
    },
    modifier_groups: [],
    selections_valid: true,
    selection_reasons: [],
    menu_revision: 1,
    evaluated_at: "2026-12-03T00:00:00Z",
  }
}

test("collects multiple keyset pages without duplicates and preserves Branch scope", async () => {
  const calls: Array<{ branchId: string; after: string | null }> = []
  const pages: BranchMenuPage[] = [
    {
      branchId: "branch-1",
      items: Array.from({ length: 50 }, (_, index) => item(index)),
      nextCursor: "cursor-50",
      hasMore: true,
    },
    {
      branchId: "branch-1",
      items: Array.from({ length: 5 }, (_, index) => item(index + 50)),
      nextCursor: null,
      hasMore: false,
    },
  ]
  const reader: BranchMenuPageReader = async (branchId, after) => {
    calls.push({ branchId, after })
    const page = pages.shift()
    if (!page) throw new Error("unexpected page")
    return page
  }

  const menu = await collectBranchMenuPages("branch-1", reader)

  expect(menu.items.map((entry) => entry.variant_id)).toEqual(
    Array.from({ length: 55 }, (_, index) => `variant-${index}`)
  )
  expect(calls).toEqual([
    { branchId: "branch-1", after: null },
    { branchId: "branch-1", after: "cursor-50" },
  ])
})

test("treats exactly 50 entries and an empty menu as complete", async () => {
  const exactlyFifty = await collectBranchMenuPages("branch-1", async () => ({
    branchId: "branch-1",
    items: Array.from({ length: 50 }, (_, index) => item(index)),
    nextCursor: null,
    hasMore: false,
  }))
  const empty = await collectBranchMenuPages("branch-1", async () => ({
    branchId: "branch-1",
    items: [],
    nextCursor: null,
    hasMore: false,
  }))

  expect(exactlyFifty.items).toHaveLength(50)
  expect(empty.items).toEqual([])
})

test("rejects a later-page failure without returning partial menu data", async () => {
  let calls = 0
  const reader: BranchMenuPageReader = async () => {
    calls += 1
    if (calls === 2) throw new Error("later page unavailable")
    return {
      branchId: "branch-1",
      items: Array.from({ length: 50 }, (_, index) => item(index)),
      nextCursor: "cursor-50",
      hasMore: true,
    }
  }

  await expect(collectBranchMenuPages("branch-1", reader)).rejects.toThrow("later page unavailable")
})

test("rejects scope drift and repeated cursors instead of looping", async () => {
  await expect(
    collectBranchMenuPages("branch-1", async () => ({
      branchId: "branch-2",
      items: [],
      nextCursor: null,
      hasMore: false,
    }))
  ).rejects.toThrow("Phạm vi thực đơn chi nhánh đã thay đổi trong khi phân trang")

  await expect(
    collectBranchMenuPages("branch-1", async () => ({
      branchId: "branch-1",
      items: [],
      nextCursor: "same-cursor",
      hasMore: true,
    }))
  ).rejects.toThrow("Vị trí phân trang thực đơn chi nhánh bị lặp lại")
})

test("enforces a finite page safety bound", async () => {
  let page = 0
  await expect(
    collectBranchMenuPages("branch-1", async () => {
      page += 1
      return {
        branchId: "branch-1",
        items: [],
        nextCursor: `cursor-${page}`,
        hasMore: true,
      }
    })
  ).rejects.toThrow("Phân trang thực đơn chi nhánh vượt quá giới hạn an toàn")
  expect(page).toBe(100)
})
