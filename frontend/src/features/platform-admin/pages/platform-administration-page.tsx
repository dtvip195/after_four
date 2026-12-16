import { Building2, CheckCircle2, Plus, RefreshCw, ShieldAlert, UserPlus, UsersRound } from "lucide-react"
import { useCallback, useEffect, useRef, useState } from "react"
import { Navigate, useParams } from "react-router"
import { messages } from "@after-four/contracts"

import { Alert, AlertDescription, AlertTitle } from "@/components/ui/alert"
import { Badge } from "@/components/ui/badge"
import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { FormValidationSummary } from "@/components/ui/form-validation"
import { Input } from "@/components/ui/input"
import { Label } from "@/components/ui/label"
import { asRecord, commandAdministration, PlatformApiError, readAdministration } from "@/features/platform-admin/platform-api"
import { platformNavigation } from "@/features/platform-admin/platform-navigation"
import { useFormValidation } from "@/hooks/use-form-validation"

import type { FormEvent } from "react"
import type { PlatformSection } from "@/features/platform-admin/platform-navigation"
import type { FieldErrors } from "@/components/ui/form-validation"

type Row = Record<string, unknown>
type OwnerFieldName = "ownerId" | "name" | "email" | "password" | "passwordConfirmation"
type OwnerFieldErrors = Partial<Record<OwnerFieldName, string>>
type BrandField = "name" | "slug"
type AssignmentField = "owner"

const ownerFieldIds: Record<OwnerFieldName, string> = {
  ownerId: "field-owner-id",
  name: "field-owner-name",
  email: "field-owner-email",
  password: "field-initial-password",
  passwordConfirmation: "field-confirm-password",
}
const brandFieldIds: Record<BrandField, string> = { name: "field-brand-name", slug: "field-brand-id-slug" }
const assignmentFieldIds: Record<AssignmentField, string> = { owner: "available-owner" }

function rows(value: unknown): Row[] { return Array.isArray(value) ? value.map(asRecord) : [] }
function text(value: unknown) { return typeof value === "string" || typeof value === "number" ? String(value) : "—" }

const endpoint: Record<PlatformSection, string> = {
  overview: "overview",
  brands: "brands",
  owners: "owners",
  security: "security",
  notifications: "overview",
  audit: "audit-events",
  support: "support-access",
  settings: "settings",
  operations: "operations",
}

function PlatformAdministrationPage() {
  const params = useParams<{ section: string }>()
  const section = platformNavigation.some((item) => item.id === params.section) ? params.section as PlatformSection : null
  const [data, setData] = useState<Row>({})
  const [brandDetail, setBrandDetail] = useState<Row | null>(null)
  const [selectedBrandId, setSelectedBrandId] = useState("")
  const [name, setName] = useState("")
  const [slug, setSlug] = useState("")
  const [ownerId, setOwnerId] = useState("")
  const [email, setEmail] = useState("")
  const [password, setPassword] = useState("")
  const [passwordConfirmation, setPasswordConfirmation] = useState("")
  const [selectedOwnerIdentityId, setSelectedOwnerIdentityId] = useState("")
  const [busy, setBusy] = useState(false)
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState<string | null>(null)
  const [message, setMessage] = useState<string | null>(null)
  const [invitationToken, setInvitationToken] = useState<string | null>(null)
  const [invitationExpiresAt, setInvitationExpiresAt] = useState<string | null>(null)
  const [ownerFieldErrors, setOwnerFieldErrors] = useState<OwnerFieldErrors>({})
  const [ownerCommandError, setOwnerCommandError] = useState<string | null>(null)
  const ownerErrorSummaryRef = useRef<HTMLDivElement>(null)
  const ownerSubmissionInFlight = useRef(false)
  const brandValidation = useFormValidation<BrandField>()
  const assignmentValidation = useFormValidation<AssignmentField>()

  const load = useCallback(async (preferredBrandId?: string) => {
    if (!section) return
    setLoading(true); setError(null)
    try {
      const payload = await readAdministration(endpoint[section])
      setData(payload)
      if (section === "brands") {
        const brandRows = rows(payload.brands)
        const brandId = preferredBrandId || selectedBrandId || text(brandRows[0]?.id)
        if (brandId !== "—") {
          setSelectedBrandId(brandId)
          setBrandDetail(await readAdministration(`brands/${brandId}`))
        } else setBrandDetail(null)
      }
    } catch (caught: unknown) {
      setError(caught instanceof Error ? caught.message : messages.platform_root.errors.platform_administration_load_failed)
    } finally { setLoading(false) }
  }, [section, selectedBrandId])

  useEffect(() => { queueMicrotask(() => { void load() }) }, [load])

  useEffect(() => {
    if (ownerCommandError || Object.keys(ownerFieldErrors).length > 0) {
      ownerErrorSummaryRef.current?.focus()
    }
  }, [ownerCommandError, ownerFieldErrors])

  async function run(
    action: () => Promise<Row>,
    success: string,
    preferredBrandId?: (result: Row) => string | undefined,
  ) {
    setBusy(true); setError(null); setMessage(null)
    try {
      const result = await action()
      const brandId = preferredBrandId?.(result)
      if (brandId) setSelectedBrandId(brandId)
      setMessage(success); setName(""); setSlug(""); setOwnerId(""); setEmail(""); setPassword(""); setPasswordConfirmation(""); setSelectedOwnerIdentityId("")
      await load(brandId)
    } catch (caught: unknown) { setError(caught instanceof Error ? caught.message : messages.platform_root.errors.platform_administration_command_failed) }
    finally { setBusy(false) }
  }

  async function createBrand(event: FormEvent) {
    event.preventDefault()
    const normalizedName = name.trim()
    const normalizedSlug = slug.trim()
    const validationErrors: FieldErrors<BrandField> = {}
    if (!normalizedName) validationErrors.name = messages.brand.errors.brand_name_required
    else if (normalizedName.length > 200) validationErrors.name = messages.brand.errors.brand_name_invalid
    if (!normalizedSlug) validationErrors.slug = messages.brand.errors.brand_slug_required
    else if (!/^[a-z0-9][a-z0-9-]{1,79}$/.test(normalizedSlug)) validationErrors.slug = messages.brand.errors.brand_slug_invalid
    if (!brandValidation.applyFieldErrors(validationErrors)) return
    await run(
      () => commandAdministration("brands", "platform.brand.create", { name: normalizedName, slug: normalizedSlug }),
      messages.brand.success.created,
      (result) => {
        const id = asRecord(result.brand).id
        return typeof id === "string" ? id : undefined
      },
    )
  }

  async function inviteOwner() {
    const validationErrors: FieldErrors<AssignmentField> = {}
    if (!selectedOwnerIdentityId) validationErrors.owner = messages.brand.errors.owner_assignment_required
    if (!assignmentValidation.applyFieldErrors(validationErrors)) return
    setBusy(true); setError(null); setMessage(null); setInvitationToken(null); setInvitationExpiresAt(null)
    try {
      const result = await commandAdministration(`brands/${selectedBrandId}/owners`, "platform.owner.assignment_invitation.create", { owner_identity_id: selectedOwnerIdentityId }, { targetId: selectedBrandId })
      const token = result.delivery_token
      const expiresAt = asRecord(result.invitation).expires_at
      if (typeof token !== "string" || typeof expiresAt !== "string") throw new PlatformApiError(502, "invalid_response", messages.common.errors.request_failed)
      setInvitationToken(token); setInvitationExpiresAt(expiresAt); setSelectedOwnerIdentityId("")
      setMessage(messages.owner.success.admission_invitation_issued)
      await load(selectedBrandId)
    } catch (caught: unknown) {
      setError(caught instanceof Error ? caught.message : messages.platform_root.errors.platform_administration_command_failed)
    } finally { setBusy(false) }
  }

  async function createOwner(event: FormEvent) {
    event.preventDefault()
    if (ownerSubmissionInFlight.current || busy) return

    const validationErrors: OwnerFieldErrors = {}
    const normalizedOwnerId = ownerId.trim()
    const normalizedName = name.trim()
    const normalizedEmail = email.trim()
    if (!normalizedOwnerId) validationErrors.ownerId = messages.owner.errors.id_required
    else if (!/^[A-Za-z0-9][A-Za-z0-9._-]{2,99}$/.test(normalizedOwnerId)) {
      validationErrors.ownerId = messages.owner.errors.id_invalid
    }
    if (!normalizedName) validationErrors.name = messages.owner.errors.name_required
    else if (normalizedName.length > 120) validationErrors.name = messages.owner.errors.name_invalid
    if (!normalizedEmail) validationErrors.email = messages.owner.errors.owner_email_required
    else if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(normalizedEmail)) validationErrors.email = messages.owner.errors.owner_email_invalid
    if (!password) validationErrors.password = messages.owner.errors.password_required
    else if (password.length < 12 || password.length > 128) {
      validationErrors.password = messages.owner.errors.password_invalid
    }
    if (!passwordConfirmation) {
      validationErrors.passwordConfirmation = messages.owner.errors.password_confirmation_required
    } else if (password !== passwordConfirmation) {
      validationErrors.passwordConfirmation = messages.owner.errors.password_confirmation_mismatch
    }

    setOwnerFieldErrors(validationErrors)
    setOwnerCommandError(null)
    setMessage(null)
    if (Object.keys(validationErrors).length > 0) return

    ownerSubmissionInFlight.current = true
    setBusy(true); setError(null)
    try {
      await commandAdministration("owners", "platform.owner.create", {
        owner_id: normalizedOwnerId,
        owner_name: normalizedName,
        email: normalizedEmail,
        password,
        password_confirmation: passwordConfirmation,
      })
      setMessage(messages.owner.success.created)
      setName(""); setOwnerId(""); setEmail(""); setPassword(""); setPasswordConfirmation("")
      await load()
    } catch (caught: unknown) {
      if (caught instanceof PlatformApiError && ["id_taken", "conflict"].includes(caught.code)) {
        setOwnerFieldErrors({ ownerId: messages.owner.errors.id_taken })
      } else {
        setOwnerCommandError(caught instanceof Error ? caught.message : messages.owner.errors.owner_creation_failed)
      }
    } finally {
      ownerSubmissionInFlight.current = false
      setBusy(false)
    }
  }

  function updateOwnerField(field: OwnerFieldName, value: string) {
    if (field === "ownerId") setOwnerId(value)
    else if (field === "name") setName(value)
    else if (field === "email") setEmail(value)
    else if (field === "password") setPassword(value)
    else setPasswordConfirmation(value)
    setOwnerFieldErrors((current) => {
      if (!current[field]) return current
      const next = { ...current }
      delete next[field]
      return next
    })
    setOwnerCommandError(null)
  }

  async function selectBrand(brandId: string) {
    setSelectedBrandId(brandId); setSelectedOwnerIdentityId(""); setLoading(true)
    try { setBrandDetail(await readAdministration(`brands/${brandId}`)) }
    catch (caught: unknown) { setError(caught instanceof Error ? caught.message : messages.platform_root.errors.brand_detail_load_failed) }
    finally { setLoading(false) }
  }

  if (!section) return <Navigate to="/platform/administration/overview" replace />
  const brandRows = rows(data.brands)
  const ownerRows = rows(data.owners)
  const assignments = rows(brandDetail?.owner_assignments)
  const availableOwners = rows(brandDetail?.available_owners)

  return <div className="mx-auto max-w-[1400px] space-y-6 p-4 sm:p-6 lg:p-8">
    <div className="flex flex-col items-start justify-between gap-4 border-b border-white/8 pb-6 sm:flex-row sm:items-end"><div><p className="font-mono text-xs tracking-[0.18em] text-emerald-400 uppercase">Platform Root control plane</p><h1 className="mt-2 text-3xl font-semibold capitalize">{section.replaceAll("_", " ")}</h1><p className="mt-2 max-w-3xl text-sm text-slate-400">Root creates Owners and Brands independently, then issues a 72-hour assignment invitation for any eligible Owner. Branch and workforce creation are intentionally absent.</p></div><Button variant="outline" className="min-h-target" onClick={() => void load()} disabled={loading}><RefreshCw className={loading ? "animate-spin" : ""} />Refresh</Button></div>
    {error && <Alert variant="destructive"><ShieldAlert /><AlertTitle>{messages.common.errors.request_failed_title}</AlertTitle><AlertDescription>{error}</AlertDescription></Alert>}
    {message && <Alert className="border-emerald-400/25 bg-emerald-400/8 text-emerald-100"><CheckCircle2 /><AlertDescription>{message}</AlertDescription></Alert>}
    {invitationToken && <Alert className="border-amber-400/30 bg-amber-400/8 text-amber-50"><ShieldAlert /><AlertTitle>Copy this delivery token now</AlertTitle><AlertDescription className="space-y-2"><p>It is shown only in this response and expires at {invitationExpiresAt}. Deliver it through the approved secure channel; no Owner authority exists until acceptance.</p><code className="block break-all rounded bg-black/30 p-3 font-mono text-xs" data-testid="owner-assignment-invitation-token">{invitationToken}</code><Button type="button" variant="outline" onClick={() => { setInvitationToken(null); setInvitationExpiresAt(null) }}>I stored the token securely</Button></AlertDescription></Alert>}

    {section === "overview" && <MetricGrid counts={asRecord(data.counts ?? {})} />}

    {section === "brands" && <div className="grid gap-6 lg:grid-cols-[minmax(0,1fr)_minmax(24rem,1fr)]">
      <div className="space-y-6"><Card className="border-white/8 bg-[#151e22] text-slate-100"><CardHeader><CardTitle className="flex items-center gap-2"><Building2 className="size-5" />Create Brand</CardTitle><CardDescription className="text-slate-400">A Brand is created independently, without an Owner assignment or Branch.</CardDescription></CardHeader><CardContent><form className="grid gap-4" noValidate onSubmit={(event) => void createBrand(event)}>{Object.keys(brandValidation.fieldErrors).length > 0 && <FormValidationSummary errors={brandValidation.fieldErrors} fieldIds={brandFieldIds} />}<Field id={brandFieldIds.name} label="Brand name" value={name} onChange={(value) => { setName(value); brandValidation.clearFieldError("name") }} error={brandValidation.fieldErrors.name} /><Field id={brandFieldIds.slug} label="Brand ID / slug" value={slug} onChange={(value) => { setSlug(value); brandValidation.clearFieldError("slug") }} error={brandValidation.fieldErrors.slug} /><Button className="min-h-target" disabled={busy}><Plus />Create Brand with TOTP step-up</Button></form></CardContent></Card><Card className="border-white/8 bg-[#151e22] text-slate-100"><CardHeader><CardTitle>Brands</CardTitle></CardHeader><CardContent className="space-y-2">{brandRows.map((brand) => <button key={text(brand.id)} type="button" onClick={() => void selectBrand(text(brand.id))} className="flex min-h-target w-full items-center justify-between rounded-lg border border-white/10 p-3 text-left hover:bg-white/5 focus-visible:outline-none focus-visible:ring-3 focus-visible:ring-emerald-400/50"><span><span className="block font-medium">{text(brand.name)}</span><span className="font-mono text-xs text-slate-400">{text(brand.slug)}</span></span><Badge>{text(brand.status)}</Badge></button>)}</CardContent></Card></div>
      <Card className="border-white/8 bg-[#151e22] text-slate-100"><CardHeader><CardTitle>Brand Detail → Owner assignment invitation</CardTitle><CardDescription className="text-slate-400">Platform Root may invite any eligible unassigned Owner. Acceptance within 72 hours creates another equal Owner assignment; no existing Owner vote or consent is required.</CardDescription></CardHeader><CardContent className="space-y-4">{brandDetail ? <>{Object.keys(assignmentValidation.fieldErrors).length > 0 && <FormValidationSummary errors={assignmentValidation.fieldErrors} fieldIds={assignmentFieldIds} />}<div><p className="text-lg font-semibold">{text(asRecord(brandDetail.brand).name)}</p><p className="font-mono text-xs text-slate-400">{selectedBrandId}</p></div><div className="space-y-2">{assignments.map((assignment) => { const owner = asRecord(assignment.owner); return <div key={text(assignment.id)} className="rounded-lg border border-white/10 p-3"><p className="font-medium">{text(owner.display_name)}</p><p className="font-mono text-xs text-slate-400">{text(owner.owner_id)}</p></div> })}</div><div className="space-y-2"><Label htmlFor={assignmentFieldIds.owner}>Existing unassigned Owner</Label><select id={assignmentFieldIds.owner} className="min-h-control w-full rounded-md border border-white/10 bg-[#151e22] px-3 text-sm" value={selectedOwnerIdentityId} onChange={(event) => { setSelectedOwnerIdentityId(event.target.value); assignmentValidation.clearFieldError("owner") }} aria-invalid={Boolean(assignmentValidation.fieldErrors.owner)} aria-describedby={assignmentValidation.fieldErrors.owner ? `${assignmentFieldIds.owner}-error` : undefined}><option value="">Select Owner…</option>{availableOwners.map((owner) => <option key={text(owner.id)} value={text(owner.id)}>{text(owner.display_name)} · {text(owner.owner_id)}</option>)}</select>{assignmentValidation.fieldErrors.owner && <p id={`${assignmentFieldIds.owner}-error`} className="text-sm text-destructive">{assignmentValidation.fieldErrors.owner}</p>}</div><Button className="min-h-target" disabled={busy} onClick={() => void inviteOwner()}><UserPlus />Invite Owner to Brand</Button></> : <p className="text-sm text-slate-400">Select a Brand.</p>}</CardContent></Card>
    </div>}

    {section === "owners" && <div className="grid gap-6 lg:grid-cols-2"><Card className="border-white/8 bg-[#151e22] text-slate-100"><CardHeader><CardTitle className="flex items-center gap-2"><UsersRound className="size-5" />Create Owner account</CardTitle><CardDescription className="text-slate-400">Creation is independent from Brand assignment. Owner MFA is not required.</CardDescription></CardHeader><CardContent className="space-y-4">{(ownerCommandError || Object.keys(ownerFieldErrors).length > 0) && <Alert ref={ownerErrorSummaryRef} tabIndex={-1} variant="destructive"><ShieldAlert /><AlertTitle>{messages.owner.errors.owner_creation_failed}</AlertTitle><AlertDescription className="space-y-2">{ownerCommandError && <p>{ownerCommandError}</p>}{Object.entries(ownerFieldErrors).length > 0 && <ul className="list-disc space-y-1 pl-5">{Object.entries(ownerFieldErrors).map(([field, fieldError]) => <li key={field}><a className="underline underline-offset-2" href={`#${ownerFieldIds[field as OwnerFieldName]}`}>{fieldError}</a></li>)}</ul>}</AlertDescription></Alert>}<form className="grid gap-4" noValidate onSubmit={(event) => void createOwner(event)}><Field id={ownerFieldIds.ownerId} label="Owner ID" value={ownerId} onChange={(value) => updateOwnerField("ownerId", value)} error={ownerFieldErrors.ownerId} /><Field id={ownerFieldIds.name} label="Owner name" value={name} onChange={(value) => updateOwnerField("name", value)} error={ownerFieldErrors.name} /><Field id={ownerFieldIds.email} label="Owner email" type="email" value={email} onChange={(value) => updateOwnerField("email", value)} error={ownerFieldErrors.email} /><Field id={ownerFieldIds.password} label="Initial password" type="password" value={password} onChange={(value) => updateOwnerField("password", value)} error={ownerFieldErrors.password} /><Field id={ownerFieldIds.passwordConfirmation} label="Confirm password" type="password" value={passwordConfirmation} onChange={(value) => updateOwnerField("passwordConfirmation", value)} error={ownerFieldErrors.passwordConfirmation} /><Button className="min-h-target" disabled={busy}><Plus />Create Owner with TOTP step-up</Button></form></CardContent></Card><Card className="border-white/8 bg-[#151e22] text-slate-100"><CardHeader><CardTitle>Owner directory</CardTitle></CardHeader><CardContent className="space-y-2">{ownerRows.map((owner) => <div key={text(owner.id)} className="flex items-center justify-between rounded-lg border border-white/10 p-3"><div><p className="font-medium">{text(owner.display_name)}</p><p className="font-mono text-xs text-slate-400">{text(owner.owner_id)}</p></div><div className="flex gap-2"><Badge>{text(owner.status)}</Badge><Badge variant="outline">{owner.assignment ? "assigned" : "unassigned"}</Badge></div></div>)}</CardContent></Card></div>}

    {!["overview", "brands", "owners"].includes(section) && <Card className="border-white/8 bg-[#151e22] text-slate-100"><CardHeader><CardTitle>Platform evidence</CardTitle><CardDescription>This view remains read-only in the reduced Root control plane.</CardDescription></CardHeader><CardContent><pre className="max-h-[60vh] overflow-auto whitespace-pre-wrap text-xs text-slate-400">{JSON.stringify(data, null, 2)}</pre></CardContent></Card>}
  </div>
}

function Field({ label, value, onChange, type = "text", id = `field-${label.toLowerCase().replaceAll(" ", "-")}`, error }: { label: string; value: string; onChange: (value: string) => void; type?: string; id?: string; error?: string }) { const errorId = `${id}-error`; return <div className="space-y-2"><Label htmlFor={id}>{label}</Label><Input id={id} className="min-h-control" type={type} value={value} onChange={(event) => onChange(event.target.value)} required aria-invalid={Boolean(error)} aria-describedby={error ? errorId : undefined} />{error && <p id={errorId} className="text-sm text-destructive">{error}</p>}</div> }
function MetricGrid({ counts }: { counts: Row }) { return <div className="grid gap-4 sm:grid-cols-2 lg:grid-cols-4">{Object.entries(counts).map(([key, value]) => <Card key={key} className="border-white/8 bg-[#151e22] text-slate-100"><CardContent><p className="text-xs uppercase tracking-wide text-slate-500">{key.replaceAll("_", " ")}</p><p className="mt-3 text-3xl font-semibold">{text(value)}</p></CardContent></Card>)}</div> }

export { PlatformAdministrationPage }
