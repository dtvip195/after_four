import { branchHasCapability, decodeBranchDirectory } from "@/features/branch/branch-api"

const membership = {
  id: "membership-1",
  brand_id: "brand-1",
  brand_name: "After Four",
  branch_id: "branch-1",
  branch_name: "Branch One",
  branch_timezone_name: "Asia/Ho_Chi_Minh",
  permission_profile_name: "POS Staff",
  permission_profile_version: 3,
  capability_codes: ["pos.orders.read", "pos.orders.create"],
}

describe("decodeBranchDirectory", () => {
  it("decodes only server-authorized Brand membership evidence", () => {
    expect(decodeBranchDirectory({
      memberships: [membership],
      selected_membership_id: "membership-1",
    })).toStrictEqual({
      selectedMembershipId: "membership-1",
      brands: [{
        id: "brand-1",
        name: "After Four",
        branches: [{
          id: "branch-1",
          membershipId: "membership-1",
          name: "Branch One",
          timezoneName: "Asia/Ho_Chi_Minh",
          permissionProfileName: "POS Staff",
          permissionProfileVersion: 3,
          capabilities: ["pos.orders.read", "pos.orders.create"],
        }],
      }],
    })
  })

  it("uses only the selected Branch's server-published capability set", () => {
    const branch = decodeBranchDirectory({
      memberships: [membership],
      selected_membership_id: null,
    }).brands[0].branches[0]

    expect(branchHasCapability(branch, "pos.orders.read")).toBe(true)
    expect(branchHasCapability(branch, "pos.orders.cancel.approve")).toBe(false)
    expect(branchHasCapability(null, "pos.orders.read")).toBe(false)
  })
})
