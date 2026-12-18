import { defineConfig, devices } from "@playwright/test"

const frontendPort = process.env.PLAYWRIGHT_FRONTEND_PORT ?? "5173"
const frontendURL = `http://localhost:${frontendPort}`
const externalBackendURL = process.env.PLAYWRIGHT_EXTERNAL_BACKEND_URL
const playwrightBeneficiaryEncryptionKey =
  "YWZ0ZXItZm91ci1wbGF5d3JpZ2h0LXNlY3JldC1rZXk="

// The real-API suite creates encrypted disposable bank-beneficiary fixtures.
// Keep its non-production key stable across the seed process and backend server.
process.env.AFTER_FOUR_BANK_BENEFICIARY_ENCRYPTION_KEY ??=
  playwrightBeneficiaryEncryptionKey

export default defineConfig({
  testDir: "./tests/e2e",
  outputDir: "./test-results",
  timeout: 60_000,
  fullyParallel: false,
  workers: 1,
  forbidOnly: Boolean(process.env.CI),
  retries: 0,
  reporter: [
    ["list"],
    ["html", { open: "never", outputFolder: "playwright-report" }],
  ],
  use: {
    baseURL: frontendURL,
    screenshot: "only-on-failure",
    trace: "retain-on-failure",
  },
  projects: [
    {
      name: "desktop-chromium",
      use: {
        ...devices["Desktop Chrome"],
        viewport: { width: 1440, height: 900 },
      },
    },
  ],
  webServer: [
    ...(externalBackendURL
      ? []
      : [{
          command: "cd ../backend && bin/rails server -b 127.0.0.1 -p 3000",
          url: "http://127.0.0.1:3000/health/live",
          reuseExistingServer: !process.env.CI,
          timeout: 120_000,
        }]),
    {
      command: `npm run dev -- --host 127.0.0.1 --port ${frontendPort} --strictPort`,
      url: frontendURL,
      reuseExistingServer: !process.env.CI,
      timeout: 120_000,
    },
  ],
})
