import { mkdirSync, writeFileSync } from 'node:fs';
import type { Page } from '@playwright/test';
import { test, expect } from '../fixtures/flutter';

/**
 * Client Detail's Body measurements card, against the seeded API.
 *
 * The seeded trainer is on the free plan and Robert Meyer holds no Premium of
 * his own, so the console's read is LOCKED for him: the card must say so in
 * words, and no measurement may reach the page. That is the half of the
 * feature a widget test cannot show, because the gate is the server's: the
 * values are absent from the payload, so there is nothing for the card to
 * show, and nothing in the accessibility tree to find.
 *
 * Set MEASUREMENTS_UNLOCKED=1 after giving the seeded trainer a paid licence
 * to check the populated card instead (the seed records four entries).
 *
 * Needs a live API seeded with tools/seed-review-data.mjs, so it is gated like
 * the other signed-in specs. docs/trainer-body-measurements.md.
 */
const AUDIT_ENABLED = !!process.env.AUDIT;
const UNLOCKED = !!process.env.MEASUREMENTS_UNLOCKED;

async function openClientDetail(page: Page): Promise<void> {
  await page.getByRole('button', { name: /Table view/i }).first().click({ timeout: 20_000 });
  await page
    .getByRole('button', { name: /Robert Meyer/i })
    .or(page.getByRole('progressbar', { name: /Robert Meyer/i }))
    .first()
    .click({ timeout: 20_000 });
  await page.getByText('Attendance by week').waitFor({ timeout: 30_000 });
}

test.describe('Client Detail: Body measurements', () => {
  test.skip(!AUDIT_ENABLED, 'set AUDIT=1 and run tools/seed-review-data.mjs first');

  test(UNLOCKED ? 'shows the latest values and their change' : 'is locked, in words, with no values', async ({ trainerPage: page }, info) => {
    test.setTimeout(180_000);
    await openClientDetail(page);

    if (UNLOCKED) {
      const title = page.getByText('Body measurements', { exact: true });
      await title.scrollIntoViewIfNeeded();
      await expect(title).toBeVisible();
      // The seed's newest waist, with the unit joined by a no-break space.
      await expect(page.getByText(/^92\.0\scm$/)).toBeVisible();
      // Waist went 98.5 -> 92.0.
      await expect(page.getByText('-6.5', { exact: true })).toBeVisible();
    } else {
      const locked = page.getByText('Measurements are locked');
      await locked.scrollIntoViewIfNeeded();
      await expect(locked).toBeVisible();
      await expect(page.getByText(/part of Premium/)).toBeVisible();
      await expect(page.getByText(/\d\scm/)).toHaveCount(0);
      await expect(page.getByText('98.5')).toHaveCount(0);
    }

    // Looked at by eye as well: the card must not be cut off or wrapped.
    await page.waitForTimeout(800);
    const shot = await page.screenshot({ fullPage: false });
    await info.attach('client-detail-measurements', { body: shot, contentType: 'image/png' });
    // SHOT_DIR keeps the picture beside the run, for a look by eye.
    if (process.env.SHOT_DIR) {
      mkdirSync(process.env.SHOT_DIR, { recursive: true });
      writeFileSync(`${process.env.SHOT_DIR}/${info.project.name}-${UNLOCKED ? 'unlocked' : 'locked'}.png`, shot);
    }
  });
});
