import { useCallback, useEffect, useLayoutEffect, useRef, useState } from "react"

import { asRecord, readAdministration } from "@/features/platform-admin/platform-api"

import type { PlatformSection } from "@/features/platform-admin/platform-navigation"

type Row = Record<string, unknown>

const endpoints: Record<Exclude<PlatformSection, "notifications" | "organizations">, string> = {
  overview: "overview",
  brands: "brands",
  owners: "owners",
  accounts: "accounts",
  security: "security",
  audit: "audit-events",
  support: "support-access",
  settings: "settings",
  operations: "operations",
}

function usePlatformAdministrationData(section: PlatformSection | null) {
  const [data, setData] = useState<Row>({})
  const [brands, setBrands] = useState<Row[]>([])
  const [organizations, setOrganizations] = useState<Row[]>([])
  const [loading, setLoading] = useState(true)
  const [loadError, setLoadError] = useState<string | null>(null)
  const [brandId, setBrandId] = useState("")
  const [organizationId, setOrganizationId] = useState("")
  const loadSequence = useRef(0)
  const sectionRef = useRef<PlatformSection | null>(section)
  useLayoutEffect(() => { sectionRef.current = section }, [section])

  const load = useCallback(async (requestedSection?: PlatformSection | null) => {
    const scopeSection = requestedSection ?? section
    if (!scopeSection) return
    if (sectionRef.current !== scopeSection) return
    const requestId = ++loadSequence.current
    setLoading(true)
    setLoadError(null)
    try {
      if (scopeSection === "notifications") {
        setData({})
        return
      }
      const brandPayload = await readAdministration("brands")
      if (requestId !== loadSequence.current || sectionRef.current !== scopeSection) return
      const brandRows = Array.isArray(brandPayload.brands) ? brandPayload.brands.map(asRecord) : []
      setBrands(brandRows)
      setBrandId((current) => current || (typeof brandRows[0]?.id === "string" ? brandRows[0].id : ""))

      let payload: Row
      if (scopeSection === "organizations") {
        const [organizationPayload, branchPayload] = await Promise.all([
          readAdministration("organizations"),
          readAdministration("branches"),
        ])
        if (requestId !== loadSequence.current || sectionRef.current !== scopeSection) return
        payload = { ...organizationPayload, ...branchPayload }
        const organizationRows = Array.isArray(organizationPayload.organizations)
          ? organizationPayload.organizations.map(asRecord)
          : []
        setOrganizations(organizationRows)
        setOrganizationId((current) => current || (typeof organizationRows[0]?.id === "string" ? organizationRows[0].id : ""))
      } else {
        payload = await readAdministration(endpoints[scopeSection])
      }
      if (requestId === loadSequence.current && sectionRef.current === scopeSection) setData(payload)
    } catch (reason: unknown) {
      if (requestId === loadSequence.current && sectionRef.current === scopeSection) {
        setLoadError(reason instanceof Error ? reason.message : "Unable to load Platform Administration.")
      }
    } finally {
      if (requestId === loadSequence.current && sectionRef.current === scopeSection) setLoading(false)
    }
  }, [section])

  // Fetching the selected control-plane section is the external synchronization performed here.
  // oxlint-disable-next-line react/set-state-in-effect
  useEffect(() => { void load() }, [load])

  const compatibleOrganizations = organizations.filter((organization) => organization.brand_id === brandId)
  const compatibleOrganizationId = compatibleOrganizations.some((organization) => organization.id === organizationId)
    ? organizationId
    : (typeof compatibleOrganizations[0]?.id === "string" ? compatibleOrganizations[0].id : "")

  return {
    data, brands, organizations, loading, loadError, brandId, setBrandId,
    organizationId: compatibleOrganizationId, setOrganizationId, load,
  }
}

export { usePlatformAdministrationData }
