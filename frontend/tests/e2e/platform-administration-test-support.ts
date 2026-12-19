import { execFileSync } from "node:child_process"
import { createHmac, randomBytes } from "node:crypto"
import path from "node:path"
import type { Page } from "@playwright/test"

type PlatformFixture = {
  bootstrap_token: string
  device_identity: string
}

const backendDirectory = path.resolve(import.meta.dirname, "../../../backend")

function railsRunner(operation: "seed" | "totp-code" | "fresh-root-totp" | "seed-branch-readiness", input?: unknown) {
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

function outputPayload<T>(output: string, prefix: string) {
  const line = output.split("\n").find((candidate) => candidate.startsWith(prefix))
  if (!line) throw new Error(`Platform E2E support did not return ${prefix}: ${output}`)
  return JSON.parse(line.slice(prefix.length)) as T
}

function seedPlatformFixture() {
  return outputPayload<PlatformFixture>(railsRunner("seed"), "E2E_PLATFORM_FIXTURE=")
}

function totpCode(secret: string) {
  return outputPayload<{ code: string }>(
    railsRunner("totp-code", { secret }),
    "E2E_TOTP=",
  ).code
}

function freshRootTotp() {
  return outputPayload<{ code: string }>(
    railsRunner("fresh-root-totp"),
    "E2E_TOTP=",
  ).code
}

function seedBranchReadiness(brandSlug: string, branchName: string) {
  return outputPayload<{ brand_id: string; branch_id: string }>(
    railsRunner("seed-branch-readiness", { brand_slug: brandSlug, branch_name: branchName }),
    "E2E_BRANCH_READINESS=",
  )
}

function installManagedDeviceIngress(page: Page, deviceIdentity: string) {
  const signingKey = process.env.AFTER_FOUR_E2E_DEVICE_SIGNING_KEY
  if (!signingKey) throw new Error("AFTER_FOUR_E2E_DEVICE_SIGNING_KEY is required")

  return page.route("**/api/v1/platform/**", async (route) => {
    const request = route.request()
    const url = new URL(request.url())
    const timestamp = Math.floor(Date.now() / 1000).toString()
    const nonce = randomBytes(18).toString("base64url")
    const canonical = [
      "after-four-root-device-v1",
      request.method().toUpperCase(),
      url.pathname,
      deviceIdentity,
      timestamp,
      nonce,
    ].join("\n")
    const proof = createHmac("sha256", signingKey).update(canonical).digest("hex")
    await route.continue({
      headers: {
        ...request.headers(),
        "x-after-four-device-id": deviceIdentity,
        "x-after-four-device-timestamp": timestamp,
        "x-after-four-device-nonce": nonce,
        "x-after-four-device-proof": proof,
        "x-after-four-ingress-plane": "private-root",
      },
    })
  })
}

export { freshRootTotp, installManagedDeviceIngress, seedBranchReadiness, seedPlatformFixture, totpCode }
export type { PlatformFixture }
