const { test, expect } = require('@playwright/test');
const { signUp, signIn } = require('./helpers/auth');

test.describe('auth pages are working', () => {
  test('signup page loads', async ({ page }) => {
    const response = await page.goto('/users/sign_up');
    expect(response && response.ok()).toBeTruthy();
    await expect(page.getByRole('heading', { name: 'Empieza a entender a dónde se va tu plata.' })).toBeVisible();
    await expect(page.getByRole('heading', { name: 'Crea tu cuenta gratis' })).toBeVisible();
    await expect(page.locator('#user_email')).toBeVisible();
    await expect(page.locator('.auth-register-logo.auth-brand-logo-light')).toBeVisible();
    await expect(page.locator('.auth-register-logo.auth-brand-logo-dark')).toBeHidden();
  });

  test('login page loads', async ({ page }) => {
    const response = await page.goto('/users/sign_in');
    expect(response && response.ok()).toBeTruthy();
    await expect(page.getByRole('heading', { name: 'Iniciar sesión' })).toBeVisible();
    await expect(page.getByRole('button', { name: 'Iniciar sesión' })).toBeVisible();
  });

  test('user can sign up and then sign in', async ({ page }) => {
    const { email, password } = await signUp(page);
    await expect(page.getByText(email).first()).toBeVisible();

    await page.locator('.topbar .nav-item.dropdown a.nav-link').click();
    await page.getByRole('button', { name: /Cerrar sesión/ }).click();
    await signIn(page, email, password);
    await expect(page.getByText(email).first()).toBeVisible();
  });
});
