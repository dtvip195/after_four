import { defineConfig } from "@playwright/test"

export default defineConfig({
  testDir: "./tests/e2e",
  testMatch: ["pos-component-states.spec.tsx"],
  outputDir: "./test-results/components",
  fullyParallel: false,
  workers: 1,
  retries: 0,
  reporter: [["list"]],
})
