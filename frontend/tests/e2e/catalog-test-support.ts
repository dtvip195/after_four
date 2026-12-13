import { execFileSync } from "node:child_process"
import path from "node:path"

import { expect, type Page } from "@playwright/test"

type CatalogFixture = {
  organization_id: string
  brand_id: string
  branch_id: string
  other_branch_id: string
  username: string
  reviewer_username: string
  staff_username: string
  unassigned_username: string
  last_product_name: string
  password: string
}

const backendDirectory = path.resolve(import.meta.dirname, "../../../backend")
const projectDirectory = path.resolve(backendDirectory, "..")
const webauthnEnabledPages = new WeakSet<Page>()
const registeredPasskeyUsers = new WeakMap<Page, Set<string>>()

function railsRunner(script: string, ...arguments_: string[]) {
  if (!process.env.CI) {
    const composeProject = process.env.E2E_DOCKER_COMPOSE_PROJECT
    return execFileSync(
      "docker",
      [
        "compose",
        ...(composeProject ? ["-p", composeProject] : []),
        "-f",
        "backend/compose.yml",
        "exec",
        "-T",
        "backend",
        "bundle",
        "exec",
        "rails",
        "runner",
        script,
        ...arguments_,
      ],
      { cwd: projectDirectory, encoding: "utf8" }
    )
  }
  return execFileSync(
    "bundle",
    ["exec", "rails", "runner", script, ...arguments_],
    { cwd: backendDirectory, encoding: "utf8" }
  )
}

function seedCatalogFixture(): CatalogFixture {
  const output = railsRunner("script/catalog_e2e_seed.rb")
  const line = output.split("\n").find((candidate) => candidate.startsWith("E2E_FIXTURE="))
  if (!line) throw new Error(`Catalog E2E seed did not return fixture evidence: ${output}`)
  return JSON.parse(line.slice("E2E_FIXTURE=".length)) as CatalogFixture
}

function grantCatalogAssurances(username: string) {
  railsRunner("script/catalog_e2e_grant_assurances.rb", username)
}

async function grantPosAssurances(page: Page, username: string) {
  railsRunner("script/pos_frontend_e2e_grant_assurances.rb", username)
  if (!webauthnEnabledPages.has(page)) {
    const cdp = await page.context().newCDPSession(page)
    await cdp.send("WebAuthn.enable")
    await cdp.send("WebAuthn.addVirtualAuthenticator", {
      options: {
        protocol: "ctap2",
        transport: "internal",
        hasResidentKey: true,
        hasUserVerification: true,
        automaticPresenceSimulation: true,
        isUserVerified: true,
      },
    })
    webauthnEnabledPages.add(page)
  }
  await page.goto("/security")
  const registeredUsers = registeredPasskeyUsers.get(page) ?? new Set<string>()
  registeredPasskeyUsers.set(page, registeredUsers)
  if (registeredUsers.has(username)) {
    await page.getByRole("button", { name: "Xác minh Session MFA" }).click()
    await expect(page.getByText(/^Session MFA có hiệu lực đến /)).toBeVisible()
    return
  }
  await page.getByLabel("Tên thiết bị").fill(`Playwright ${username}`)
  await page.getByRole("button", { name: "Đăng ký passkey" }).click()
  await expect(page.getByText(
    "Passkey đã được đăng ký và Session MFA cho phiên hiện tại đã được thiết lập."
  )).toBeVisible()
  registeredUsers.add(username)
}

function drainPreparationDispatches(orderNumber: string) {
  railsRunner("script/pos_frontend_e2e_drain_preparation.rb", orderNumber)
}

async function signIn(page: Page, fixture: CatalogFixture) {
  await signInAs(page, fixture, fixture.username)
}

async function signInAs(page: Page, fixture: CatalogFixture, username: string) {
  await page.goto("/sign-in")
  await page.getByLabel("Organization ID").fill(fixture.organization_id)
  await page.getByLabel("Tên đăng nhập").fill(username)
  await page.getByLabel("Mật khẩu").fill(fixture.password)
  await page.getByRole("button", { name: "Đăng nhập", exact: true }).click()
  await expect(page).toHaveURL(/\/menu$/)
}

function revokeCatalogSessions(username: string) {
  railsRunner("script/catalog_e2e_revoke_sessions.rb", username)
}

function expireCatalogSessions(username: string) {
  railsRunner("script/catalog_e2e_expire_sessions.rb", username)
}

async function unlockCatalogContext(page: Page, fixture: CatalogFixture) {
  grantCatalogAssurances(fixture.username)
  await page.reload()
  const retry = page.getByRole("button", { name: "Thử lại" })
  if (await retry.isVisible().catch(() => false)) await retry.click()
  await expect(page.getByLabel("Brand")).toContainText("AF Playwright")
  await expect(page.getByLabel("Branch", { exact: true })).toContainText("Playwright Branch")
}

export {
  drainPreparationDispatches,
  expireCatalogSessions,
  grantCatalogAssurances,
  grantPosAssurances,
  revokeCatalogSessions,
  seedCatalogFixture,
  signIn,
  signInAs,
  unlockCatalogContext,
}
export type { CatalogFixture }
