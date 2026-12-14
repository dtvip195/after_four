import { useCallback, useEffect, useRef, useState } from "react"

import { commandOwnerAdministration, readOwnerAdministration } from "@/features/owner-admin/owner-api"
import { asRecord } from "@/features/platform-admin/platform-api"

type Row = Record<string, unknown>
type CommandRunner = (
  command: () => Promise<Row>,
  success: string,
  afterSuccess?: () => void,
) => Promise<void>
type OwnerAdministrationActions = {
  createOrganization: (input: { brandId: string; name: string }) => Promise<Row>
  createBranch: (input: {
    brandId: string
    organizationId: string
    name: string
    timezoneName: string
  }) => Promise<Row>
  inviteWorkforce: (input: {
    brandId: string
    organizationId: string
    branchId: string
    username: string
    email: string
    roleCode: string
  }) => Promise<Row>
  createWorkforceDelegation: (input: {
    brandId: string
    organizationId: string
    branchId: string
    managerUserId: string
    durationHours: number
  }) => Promise<Row>
  proposeOwner: (input: {
    brandId: string
    email: string
    displayName: string
    reason: string
  }) => Promise<Row>
}

function rows(value: unknown) { return Array.isArray(value) ? value.map(asRecord) : [] }

function useOwnerAdministrationController() {
  const [dashboard, setDashboard] = useState<Row>({})
  const [brandId, setBrandId] = useState("")
  const [organizations, setOrganizations] = useState<Row[]>([])
  const [branches, setBranches] = useState<Row[]>([])
  const [workforce, setWorkforce] = useState<Row>({})
  const [proposals, setProposals] = useState<Row[]>([])
  const [support, setSupport] = useState<Row[]>([])
  const [bankBeneficiaryConfigurations, setBankBeneficiaryConfigurations] = useState<Row[]>([])
  const [busy, setBusy] = useState(false)
  const [message, setMessage] = useState<string | null>(null)
  const [error, setError] = useState<string | null>(null)
  const brandLoadSequence = useRef(0)
  const brandIdRef = useRef("")

  const loadDashboard = useCallback(async () => {
    const payload = await readOwnerAdministration("dashboard")
    setDashboard(payload)
    const memberships = rows(payload.memberships)
    const firstBrand = memberships[0] && asRecord(memberships[0].brand)
    setBrandId((current) => {
      const next = current || (typeof firstBrand?.id === "string" ? firstBrand.id : "")
      brandIdRef.current = next
      return next
    })
  }, [])

  const loadBrand = useCallback(async (requestedBrandId?: string) => {
    const scopeBrandId = requestedBrandId ?? brandId
    if (!scopeBrandId) return
    const requestId = ++brandLoadSequence.current
    try {
      const [organizationPayload, branchPayload, workforcePayload, proposalPayload, supportPayload,
        bankBeneficiaryPayload] = await Promise.all([
        readOwnerAdministration(`organizations?brand_id=${encodeURIComponent(scopeBrandId)}`),
        readOwnerAdministration(`branches?brand_id=${encodeURIComponent(scopeBrandId)}`),
        readOwnerAdministration(`workforce?brand_id=${encodeURIComponent(scopeBrandId)}`),
        readOwnerAdministration(`governance-proposals?brand_id=${encodeURIComponent(scopeBrandId)}`),
        readOwnerAdministration(`support-access?brand_id=${encodeURIComponent(scopeBrandId)}`),
        readOwnerAdministration(`bank-beneficiary-configurations?brand_id=${encodeURIComponent(scopeBrandId)}`),
      ])
      if (requestId !== brandLoadSequence.current || brandIdRef.current !== scopeBrandId) return

      const organizationRows = rows(organizationPayload.organizations)
      const branchRows = rows(branchPayload.branches)
      setOrganizations(organizationRows)
      setBranches(branchRows)
      setWorkforce(workforcePayload)
      setProposals(rows(proposalPayload.proposals))
      setSupport(rows(supportPayload.grants))
      setBankBeneficiaryConfigurations(rows(bankBeneficiaryPayload.configurations))
    } catch (value: unknown) {
      if (requestId === brandLoadSequence.current && brandIdRef.current === scopeBrandId) throw value
    }
  }, [brandId])

  // These effects synchronize the active Owner and Brand scopes with their server representations.
  // oxlint-disable-next-line react/set-state-in-effect
  useEffect(() => { void loadDashboard().catch((value: unknown) => setError(value instanceof Error ? value.message : "Unable to load.")) }, [loadDashboard])
  // oxlint-disable-next-line react/set-state-in-effect
  useEffect(() => { void loadBrand().catch((value: unknown) => setError(value instanceof Error ? value.message : "Unable to load Brand.")) }, [loadBrand])

  const actions: OwnerAdministrationActions = {
    createOrganization: (input) => commandOwnerAdministration("organizations", {
      brand_id: input.brandId,
      name: input.name,
    }),
    createBranch: (input) => commandOwnerAdministration("branches", {
      brand_id: input.brandId,
      organization_id: input.organizationId,
      name: input.name,
      timezone_name: input.timezoneName,
    }),
    inviteWorkforce: (input) => commandOwnerAdministration("workforce-invitations", {
      brand_id: input.brandId,
      organization_id: input.organizationId,
      branch_id: input.branchId,
      username: input.username,
      email: input.email,
      role_code: input.roleCode,
    }),
    createWorkforceDelegation: (input) => commandOwnerAdministration("workforce-delegations", {
      brand_id: input.brandId,
      organization_id: input.organizationId,
      branch_id: input.branchId,
      manager_user_id: input.managerUserId,
      duration_hours: input.durationHours,
    }),
    proposeOwner: (input) => commandOwnerAdministration("governance-proposals", {
      brand_id: input.brandId,
      action_code: "add",
      target_email: input.email,
      target_display_name: input.displayName,
      reason: input.reason,
    }),
  }

  const run: CommandRunner = async (command, success, afterSuccess) => {
    const commandBrandId = brandIdRef.current
    setBusy(true)
    setError(null)
    setMessage(null)
    try {
      const result = await command()
      afterSuccess?.()
      setMessage(typeof result.delivery_token === "string" ? `${success} Delivery token (shown once): ${result.delivery_token}` : success)
      await loadDashboard()
      if (brandIdRef.current === commandBrandId) await loadBrand(commandBrandId)
    } catch (value: unknown) {
      setError(value instanceof Error ? value.message : "Command failed.")
    } finally {
      setBusy(false)
    }
  }

  function changeBrand(id: string) {
    brandLoadSequence.current += 1
    brandIdRef.current = id
    setBrandId(id)
    setOrganizations([])
    setBranches([])
    setWorkforce({})
    setProposals([])
    setSupport([])
    setBankBeneficiaryConfigurations([])
    setError(null)
    setMessage(null)
  }

  return {
    dashboard, brandId, organizations, branches, workforce, proposals, support,
    bankBeneficiaryConfigurations,
    busy, message, error, loadBrand, run, actions, changeBrand,
  }
}

export { useOwnerAdministrationController }
export type { CommandRunner, OwnerAdministrationActions, Row }
