import { readFileSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { expect, type Page } from '@playwright/test';
import { TOTP } from 'otpauth';
import { passwordFor, totpSecretFor } from './env';

/** Keycloak's login page fields (standard keycloak.v2 theme ids). */
const KC = {
  username: '#username',
  password: '#password',
  submit: '#kc-login',
  otp: '#otp',
  error: '#input-error, #input-error-username, .kc-feedback-text, [id^="input-error"]',
} as const;

const OTP_PERIOD_SECONDS = 30;

/**
 * The 30-second window each MFA user last sent a code in. Kept in a file, not in memory, because
 * Playwright starts a new worker process after a failed test, and the next test must still know
 * which code was used (tests run one at a time, workers: 1).
 */
const OTP_STATE_FILE = join(tmpdir(), 'securehr-e2e-otp-windows.json');

function readOtpWindows(): Record<string, number> {
  try {
    return JSON.parse(readFileSync(OTP_STATE_FILE, 'utf8')) as Record<string, number>;
  } catch {
    return {};
  }
}

/**
 * A one-time code for an MFA user (Keycloak's default: SHA1, 6 digits, 30 seconds) that hasn't
 * been sent yet. Keycloak refuses a code that was already used, so when the previous sign-in of
 * the same user used the current window's code, this waits for the next window.
 */
export async function freshOtp(username: string): Promise<string> {
  const totp = new TOTP({ secret: totpSecretFor(username), digits: 6, period: OTP_PERIOD_SECONDS, algorithm: 'SHA1' });
  let window = Math.floor(Date.now() / 1000 / OTP_PERIOD_SECONDS);
  const used = readOtpWindows();
  if ((used[username] ?? -1) >= window) {
    const nextWindowMs = (window + 1) * OTP_PERIOD_SECONDS * 1000;
    // A little past the boundary, so the browser and Keycloak agree it's the new window.
    await new Promise((resolve) => setTimeout(resolve, nextWindowMs - Date.now() + 500));
    window += 1;
  }
  writeFileSync(OTP_STATE_FILE, JSON.stringify({ ...used, [username]: window }));
  return totp.generate({ timestamp: window * OTP_PERIOD_SECONDS * 1000 });
}

/** Fills Keycloak's login form. The page must already be on Keycloak's sign-in screen. */
export async function submitCredentials(page: Page, username: string, password: string): Promise<void> {
  await page.locator(KC.username).fill(username);
  await page.locator(KC.password).fill(password);
  await page.locator(KC.submit).click();
}

/**
 * Signs in through Keycloak from wherever the app sent the browser, answering the one-time code
 * prompt when Keycloak asks for it (HR_ADMIN and AUDITOR, Section 0.5).
 */
export async function signIn(page: Page, username: string, options: { mfa?: boolean } = {}): Promise<void> {
  await expect(page.locator(KC.username)).toBeVisible();
  await submitCredentials(page, username, passwordFor(username));
  if (options.mfa) {
    await expect(page.locator(KC.otp)).toBeVisible();
    await page.locator(KC.otp).fill(await freshOtp(username));
    await page.locator(KC.submit).click();
  }
}

/** Opens the portal and signs in; resolves once the portal shows who is signed in. */
export async function signInToPortal(page: Page, username: string, options: { mfa?: boolean } = {}): Promise<void> {
  await page.goto('/');
  await signIn(page, username, options);
  await expect(page.getByLabel('Signed in as')).toContainText(username);
}

export { KC };
