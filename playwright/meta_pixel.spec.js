const { test, expect } = require('@playwright/test');

const baseURL =
  process.env.PLAYWRIGHT_BASE_URL ||
  `http://127.0.0.1:${process.env.PLAYWRIGHT_PORT || '3310'}`;

test.describe('Meta Pixel browser behavior', () => {
  test('emits one PageView and one ViewContent on pricing, even after turbo:load', async ({ page, context }) => {
    await context.addCookies([
      { name: 'yogasto_tracking_consent', value: 'granted', url: baseURL }
    ]);

    await page.route('https://connect.facebook.net/**', (route) =>
      route.fulfill({ status: 200, contentType: 'application/javascript', body: '' })
    );
    await page.route('https://www.facebook.com/**', (route) =>
      route.fulfill({ status: 204 })
    );

    await page.goto('/precios');
    await page.waitForFunction(
      () => window.__yogastoMetaPixel && window.__yogastoMetaPixel.initialized
    );

    const trackedEvents = () =>
      page.evaluate(() =>
        (window.fbq && window.fbq.queue ? window.fbq.queue : [])
          .filter((args) => args[0] === 'track')
          .map((args) => args[1])
      );

    await expect.poll(async () => (await trackedEvents()).filter((name) => name === 'PageView').length).toBe(1);
    await expect.poll(async () => (await trackedEvents()).filter((name) => name === 'ViewContent').length).toBe(1);

    const viewContent = await page.evaluate(() => {
      const event = (window.fbq.queue || []).find(
        (args) => args[0] === 'track' && args[1] === 'ViewContent'
      );
      return event ? event[2] : null;
    });
    expect(viewContent).not.toBeNull();
    // "website" is not a valid Meta content_type and triggers a console error.
    expect(viewContent).not.toHaveProperty('content_type');

    await page.evaluate(() => {
      document.dispatchEvent(new Event('turbo:load'));
      document.dispatchEvent(new Event('turbo:load'));
    });

    await expect.poll(async () => (await trackedEvents()).filter((name) => name === 'PageView').length).toBe(1);
    await expect.poll(async () => (await trackedEvents()).filter((name) => name === 'ViewContent').length).toBe(1);
  });
});
