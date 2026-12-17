import { defineConfig, devices } from '@playwright/test'

export default defineConfig({
  testDir: './tests',
  timeout: 60_000,
  fullyParallel: false,
  use: {
    baseURL: 'http://127.0.0.1:3000',
    ...(process.env.PLAYWRIGHT_CHROMIUM_EXECUTABLE_PATH
      ? { launchOptions: { executablePath: process.env.PLAYWRIGHT_CHROMIUM_EXECUTABLE_PATH } }
      : {}),
    ...devices['Desktop Chrome']
  },
  webServer: {
    command: 'pnpm dev',
    url: 'http://127.0.0.1:3000/dev/skeleton-lab',
    reuseExistingServer: true,
    timeout: 120_000
  }
})
