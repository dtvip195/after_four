import { execFileSync } from "node:child_process"
import path from "node:path"

import { expect, type Page } from "@playwright/test"

type CatalogFixture = {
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
  const fixtureOverride = process.env.CATALOG_E2E_FIXTURE
  if (fixtureOverride) return JSON.parse(fixtureOverride) as CatalogFixture

  const output = railsRunner("script/catalog_e2e_seed.rb")
  const line = output.split("\n").find((candidate) => candidate.startsWith("E2E_FIXTURE="))
  if (!line) throw new Error(`Catalog E2E seed did not return fixture evidence: ${output}`)
  return JSON.parse(line.slice("E2E_FIXTURE=".length)) as CatalogFixture
}

async function refreshPosAuthorization(page: Page) {
  await page.reload()
}

function drainPreparationDispatches(orderNumber: string) {
  railsRunner("script/pos_frontend_e2e_drain_preparation.rb", orderNumber)
}

async function signIn(page: Page, fixture: CatalogFixture) {
  await signInAs(page, fixture, fixture.username)
}

async function signInAs(page: Page, fixture: CatalogFixture, username: string) {
  await page.goto("/sign-in")
  await page.getByLabel("Mã thương hiệu").fill(fixture.brand_id)
  await page.getByLabel("Tên đăng nhập").fill(username)
  await page.getByLabel("Mật khẩu").fill(fixture.password)
  await page.getByRole("button", { name: "Đăng nhập", exact: true }).click()
  await expect(page).toHaveURL(/\/(pos|notifications|design-system|dashboard|orders)(?:\?.*)?$/, { timeout: 15_000 })
}

function revokeCatalogSessions(username: string) {
  railsRunner("script/catalog_e2e_revoke_sessions.rb", username)
}

function expireCatalogSessions(username: string) {
  railsRunner("script/catalog_e2e_expire_sessions.rb", username)
}

async function loadCatalogContext(page: Page) {
  await page.reload()
  const branch = page.getByLabel("Chi nhánh vận hành")
  const retry = page.getByRole("button", { name: "Thử lại" })
  await expect(branch.or(retry).first()).toBeVisible({ timeout: 15_000 })
  if (await retry.isVisible()) await retry.click()
  await expect(branch).toContainText("Playwright Branch", { timeout: 15_000 })
}

export {
  drainPreparationDispatches,
  expireCatalogSessions,
  refreshPosAuthorization,
  revokeCatalogSessions,
  seedCatalogFixture,
  signIn,
  signInAs,
  loadCatalogContext,
}
export type { CatalogFixture }
