import { defineConfig, devices } from "@playwright/test"

export default defineConfig({
  testDir: "./tests/planes",
  outputDir: "./test-results/planes",
  timeout: 30_000,
  fullyParallel: false,
  workers: 1,
  retries: 0,
  reporter: [["list"]],
  projects: [
    {
      name: "public-plane",
      use: { ...devices["Desktop Chrome"], baseURL: "http://127.0.0.1:5184" },
    },
    {
      name: "private-root-plane",
      use: { ...devices["Desktop Chrome"], baseURL: "http://127.0.0.1:5185" },
    },
  ],
  webServer: [
    {
      command: "VITE_APPLICATION_PLANE=public npm run dev -- --host 127.0.0.1 --port 5184 --strictPort",
      url: "http://127.0.0.1:5184/sign-in",
      reuseExistingServer: false,
      timeout: 120_000,
    },
    {
      command: "VITE_APPLICATION_PLANE=private-root npm run dev -- --host 127.0.0.1 --port 5185 --strictPort",
      url: "http://127.0.0.1:5185/platform/sign-in",
      reuseExistingServer: false,
      timeout: 120_000,
    },
  ],
})
