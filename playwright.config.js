import { defineConfig } from '@playwright/test'
export default defineConfig({
  testDir: './tests',
  timeout: 18000,
  use: {
    baseURL: 'http://localhost:3000',
    launchOptions: {
      executablePath: process.env.CHROME_BIN || undefined,
      args: ['--use-fake-device-for-media-stream', '--use-fake-ui-for-media-stream'],
    },
  },
  webServer: { command: 'npm run dev', url: 'http://localhost:3000', reuseExistingServer: true },
})
