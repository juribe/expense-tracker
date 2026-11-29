const { defineConfig } = require('@playwright/test');
const fs = require('fs');
const path = require('path');

// Keep spec-side and browser dates on the application's time zone
// (America/Bogota, see config/application.rb). CI runs in UTC, so without
// this "today" drifts a day (or month) ahead of what the app renders around
// midnight and the date-driven specs flake.
process.env.TZ = 'America/Bogota';

const port = process.env.PLAYWRIGHT_PORT || '3310';
const baseURL = process.env.PLAYWRIGHT_BASE_URL || `http://127.0.0.1:${port}`;
const baseHost = new URL(baseURL).hostname;
const dbHost = process.env.DATABASE_HOST || '127.0.0.1';
const dbPort = process.env.DATABASE_PORT || '5432';
const dbUser = process.env.DATABASE_USERNAME || process.env.USER || 'postgres';
const dbPassword = process.env.DATABASE_PASSWORD || '';
const rvm = path.join(process.env.HOME || '', '.rvm/bin/rvm');
const rubyVersionFile = path.join(__dirname, '.ruby-version');
const rubyVersion = fs.existsSync(rubyVersionFile)
  ? fs.readFileSync(rubyVersionFile, 'utf8').trim()
  : '';
const railsPrefix = fs.existsSync(rvm) && rubyVersion ? `${rvm} ${rubyVersion} do ` : '';

module.exports = defineConfig({
  testDir: './playwright',
  testMatch: '**/*.spec.js',
  timeout: 30000,
  fullyParallel: false,
  workers: Number(process.env.PLAYWRIGHT_WORKERS || 4),
  use: {
    baseURL,
    // Other specs do not exercise advertising consent. Start them with a
    // denied preference so the cookie banner cannot cover form controls; the
    // Meta Pixel spec overrides this cookie with "granted".
    storageState: {
      cookies: [
        {
          name: 'yogasto_tracking_consent',
          value: 'denied',
          domain: baseHost,
          path: '/',
          expires: -1,
          httpOnly: false,
          secure: baseURL.startsWith('https'),
          sameSite: 'Lax'
        }
      ],
      origins: []
    },
    headless: true,
    timezoneId: 'America/Bogota'
  },
  webServer: {
    command: `${railsPrefix}bin/rails server -e test -p ${port} -b 127.0.0.1`,
    env: {
      DATABASE_URL: `postgres://${dbUser}:${dbPassword}@${dbHost}:${dbPort}/expense_tracker_playwright`,
      // Enable the pixel in the Playwright server so the browser-side
      // PageView/ViewContent deduplication can be exercised.
      META_PIXEL_ID: process.env.META_PIXEL_ID || '123456789012345'
    },
    url: `http://127.0.0.1:${port}/users/sign_in`,
    reuseExistingServer: !process.env.CI,
    timeout: 120000
  }
});
