import { branchHasCapability, decodeBranchDirectory } from "@/features/branch/branch-api"

describe("decodeBranchDirectory", () => {
  it("decodes only server-authorized branch evidence", () => {
    expect(decodeBranchDirectory({
      data: {
        type: "pos_catalog_context_directory",
        id: "33333333-3333-4333-8333-333333333333",
        attributes: {
          organization_name: "AFTER FOUR",
          brands: [{
            id: "brand-1",
            name: "After Four",
            branches: [{
              id: "branch-1",
              name: "Branch One",
              timezone_name: "Asia/Ho_Chi_Minh",
              capabilities: ["pos.orders.read", "pos.orders.create"],
            }],
          }],
        },
      },
    })).toStrictEqual({
      organizationName: "AFTER FOUR",
      brands: [{
        id: "brand-1",
        name: "After Four",
        branches: [{
          id: "branch-1",
          name: "Branch One",
          timezoneName: "Asia/Ho_Chi_Minh",
          capabilities: ["pos.orders.read", "pos.orders.create"],
        }],
      }],
    })
  })

  it("uses only the selected Branch's server-published capability set", () => {
    const branch = {
      id: "branch-1",
      name: "Branch One",
      timezoneName: "Asia/Ho_Chi_Minh",
      capabilities: ["pos.orders.read"],
    }

    expect(branchHasCapability(branch, "pos.orders.read")).toBe(true)
    expect(branchHasCapability(branch, "pos.orders.cancel.approve")).toBe(false)
    expect(branchHasCapability(null, "pos.orders.read")).toBe(false)
  })
})
