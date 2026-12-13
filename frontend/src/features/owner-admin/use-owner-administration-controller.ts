import { useCallback, useEffect, useRef, useState } from "react"

import { readOwnerAdministration } from "@/features/owner-admin/owner-api"
import { asRecord } from "@/features/platform-admin/platform-api"

type Row = Record<string, unknown>

function rows(value: unknown) { return Array.isArray(value) ? value.map(asRecord) : [] }

function useOwnerAdministrationController(onCommandSuccess: () => void) {
  const [dashboard, setDashboard] = useState<Row>({})
  const [brandId, setBrandId] = useState("")
  const [organizations, setOrganizations] = useState<Row[]>([])
  const [branches, setBranches] = useState<Row[]>([])
  const [workforce, setWorkforce] = useState<Row>({})
  const [proposals, setProposals] = useState<Row[]>([])
  const [support, setSupport] = useState<Row[]>([])
  const [bankBeneficiaryConfigurations, setBankBeneficiaryConfigurations] = useState<Row[]>([])
  const [organizationId, setOrganizationId] = useState("")
  const [branchId, setBranchId] = useState("")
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
      setOrganizationId((current) => current || (typeof organizationRows[0]?.id === "string" ? organizationRows[0].id : ""))
      setBranchId((current) => current || (typeof branchRows[0]?.id === "string" ? branchRows[0].id : ""))
    } catch (value: unknown) {
      if (requestId === brandLoadSequence.current && brandIdRef.current === scopeBrandId) throw value
    }
  }, [brandId])

  // These effects synchronize the active Owner and Brand scopes with their server representations.
  // oxlint-disable-next-line react/set-state-in-effect
  useEffect(() => { void loadDashboard().catch((value: unknown) => setError(value instanceof Error ? value.message : "Unable to load.")) }, [loadDashboard])
  // oxlint-disable-next-line react/set-state-in-effect
  useEffect(() => { void loadBrand().catch((value: unknown) => setError(value instanceof Error ? value.message : "Unable to load Brand.")) }, [loadBrand])

  async function run(command: () => Promise<Row>, success: string) {
    const commandBrandId = brandIdRef.current
    setBusy(true)
    setError(null)
    setMessage(null)
    try {
      const result = await command()
      setMessage(typeof result.delivery_token === "string" ? `${success} Delivery token (shown once): ${result.delivery_token}` : success)
      onCommandSuccess()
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
    setOrganizationId("")
    setBranchId("")
    setError(null)
    setMessage(null)
  }

  return {
    dashboard, brandId, organizations, branches, workforce, proposals, support,
    bankBeneficiaryConfigurations,
    organizationId, setOrganizationId, branchId, setBranchId,
    busy, message, error, loadBrand, run, changeBrand,
  }
}

export { useOwnerAdministrationController }
export type { Row }
