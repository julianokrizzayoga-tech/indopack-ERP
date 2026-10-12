import { defineConfig, devices } from '@playwright/test';

export default defineConfig({
  testDir: './tests',
  fullyParallel: true,
  reporter: [['list'], ['html', { open: 'never' }]],
  use: {
    trace: 'on-first-retry',
  },
  projects: [
    {
      name: 'Mobile Small (320px)',
      use: {
        viewport: { width: 320, height: 640 },
        isMobile: true,
      },
    },
    {
      name: 'Mobile Standard (360px)',
      use: {
        viewport: { width: 360, height: 740 },
        isMobile: true,
      },
    },
    {
      name: 'Mobile Large (412px)',
      use: {
        viewport: { width: 412, height: 915 },
        isMobile: true,
      },
    },
  ],
});
