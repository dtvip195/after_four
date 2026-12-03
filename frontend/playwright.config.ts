import { defineConfig, devices } from "@playwright/test"

const frontendPort = process.env.PLAYWRIGHT_FRONTEND_PORT ?? "5173"
const frontendURL = `http://localhost:${frontendPort}`
const externalBackendURL = process.env.PLAYWRIGHT_EXTERNAL_BACKEND_URL

export default defineConfig({
  testDir: "./tests/e2e",
  outputDir: "./test-results",
  timeout: 60_000,
  fullyParallel: false,
  workers: 1,
  forbidOnly: Boolean(process.env.CI),
  retries: 1,
  reporter: [
    ["list"],
    ["html", { open: "never", outputFolder: "playwright-report" }],
  ],
  use: {
    baseURL: frontendURL,
    screenshot: "only-on-failure",
    trace: "on-first-retry",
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
      command: process.env.CI
        ? `npm run dev -- --host 127.0.0.1 --port ${frontendPort} --strictPort`
        : `/opt/homebrew/opt/node@24/bin/node node_modules/vite/bin/vite.js --host 127.0.0.1 --port ${frontendPort} --strictPort`,
      url: frontendURL,
      reuseExistingServer: !process.env.CI,
      timeout: 120_000,
    },
  ],
})
