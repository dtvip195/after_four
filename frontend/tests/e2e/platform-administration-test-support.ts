import { execFileSync } from "node:child_process"
import path from "node:path"

import type { CDPSession, Page } from "@playwright/test"

type PlatformFixture = {
  bootstrap_token: string
  root_email: string
  owner_email: string
}

type RootRecoveryAuthorization = {
  enrollment_token: string
}

type GovernanceAdvance = {
  proposal_id: string
  status: string
  delivery_token?: string
}

const backendDirectory = path.resolve(import.meta.dirname, "../../../backend")

function railsRunner(operation: "seed" | "expire-root-sessions" | "authorize-root-recovery" | "advance-governance", input?: unknown) {
  const executable = process.env.CI ? "bundle" : "rbenv"
  const arguments_ = process.env.CI
    ? ["exec", "rails", "runner", "script/platform_administration_e2e.rb", operation]
    : ["exec", "bundle", "exec", "rails", "runner", "script/platform_administration_e2e.rb", operation]
  return execFileSync(executable, arguments_, {
    cwd: backendDirectory,
    encoding: "utf8",
    input: input === undefined ? undefined : JSON.stringify(input),
    env: {
      ...process.env,
      RAILS_ENV: "test",
      RBENV_VERSION: process.env.RBENV_VERSION ?? "3.4.13",
    },
  })
}

function seedPlatformFixture(): PlatformFixture {
  const output = railsRunner("seed")
  const line = output.split("\n").find((candidate) => candidate.startsWith("E2E_PLATFORM_FIXTURE="))
  if (!line) throw new Error(`Platform E2E seed did not return fixture evidence: ${output}`)
  return JSON.parse(line.slice("E2E_PLATFORM_FIXTURE=".length)) as PlatformFixture
}

function expireRootSessions() {
  railsRunner("expire-root-sessions")
}

function authorizeRootRecovery(recoveryCodes: string[]): RootRecoveryAuthorization {
  const output = railsRunner("authorize-root-recovery", { recovery_codes: recoveryCodes })
  const line = output.split("\n").find((candidate) => candidate.startsWith("E2E_ROOT_RECOVERY="))
  if (!line) throw new Error(`Platform E2E recovery did not return authorization evidence: ${output}`)
  return JSON.parse(line.slice("E2E_ROOT_RECOVERY=".length)) as RootRecoveryAuthorization
}

function advanceGovernance(action: "add" | "depart" | "remove"): GovernanceAdvance {
  const output = railsRunner("advance-governance", { action })
  const line = output.split("\n").find((candidate) => candidate.startsWith("E2E_GOVERNANCE_ADVANCE="))
  if (!line) throw new Error(`Platform E2E governance advance did not return evidence: ${output}`)
  return JSON.parse(line.slice("E2E_GOVERNANCE_ADVANCE=".length)) as GovernanceAdvance
}

async function enableVirtualWebAuthn(page: Page) {
  const cdp = await page.context().newCDPSession(page)
  await cdp.send("WebAuthn.enable")
  return cdp
}

async function addAuthenticator(cdp: CDPSession, transport: "internal" | "usb", present = true) {
  const result = await cdp.send("WebAuthn.addVirtualAuthenticator", {
    options: {
      protocol: "ctap2",
      transport,
      hasResidentKey: true,
      hasUserVerification: true,
      automaticPresenceSimulation: present,
      isUserVerified: true,
    },
  })
  return result.authenticatorId
}

async function setAuthenticatorPresent(cdp: CDPSession, authenticatorId: string, present: boolean) {
  await cdp.send("WebAuthn.setAutomaticPresenceSimulation", { authenticatorId, enabled: present })
}

export {
  addAuthenticator, advanceGovernance, authorizeRootRecovery,
  enableVirtualWebAuthn,
  expireRootSessions,
  seedPlatformFixture,
  setAuthenticatorPresent,
}
export type { PlatformFixture }
