import { mkdirSync, writeFileSync } from 'node:fs';
import type { Page } from '@playwright/test';
import { test, expect } from '../fixtures/flutter';

/**
 * Client Detail's Progress photos card, against the seeded API.
 *
 * The seed uploads three photos for Robert Meyer through the API's own
 * endpoints into the local object store (Attachments__Provider=local), so this
 * reads them back the way a trainer's browser does: a list with presigned URLs,
 * thumbnails fetched from them, and a viewer that pages through all three and
 * has no delete (a client's photo is theirs to delete).
 *
 * Needs a live API seeded with tools/seed-review-data.mjs, so it is gated like
 * the other signed-in specs. docs/trainer-progress-photos.md.
 */
const AUDIT_ENABLED = !!process.env.AUDIT;

async function openClientDetail(page: Page): Promise<void> {
  await page.getByRole('button', { name: /Table view/i }).first().click({ timeout: 20_000 });
  await page
    .getByRole('button', { name: /Robert Meyer/i })
    .or(page.getByRole('progressbar', { name: /Robert Meyer/i }))
    .first()
    .click({ timeout: 20_000 });
  await page.getByText('Attendance by week').waitFor({ timeout: 30_000 });
}

test.describe('Client Detail: Progress photos', () => {
  test.skip(!AUDIT_ENABLED, 'set AUDIT=1 and run tools/seed-review-data.mjs first');

  test('lists the client\'s photos and opens them without a delete', async ({ trainerPage: page }, info) => {
    test.setTimeout(180_000);
    await openClientDetail(page);

    const title = page.getByText('Progress photos', { exact: true });
    await title.scrollIntoViewIfNeeded();
    await expect(title).toBeVisible();
    await expect(page.getByText('3 photos', { exact: true })).toBeVisible();
    const tiles = page.getByRole('button', { name: /^Progress photo from .* Open$/ });
    await expect(tiles).toHaveCount(3);

    // Looked at by eye as well: the card must not be cut off or wrapped.
    await page.waitForTimeout(800);
    const shot = await page.screenshot({ fullPage: false });
    await info.attach('client-detail-photos', { body: shot, contentType: 'image/png' });
    if (process.env.SHOT_DIR) {
      mkdirSync(process.env.SHOT_DIR, { recursive: true });
      writeFileSync(`${process.env.SHOT_DIR}/${info.project.name}-console-photos.png`, shot);
    }

    await tiles.first().click();
    await expect(page.getByText('Photo 1 of 3', { exact: true })).toBeVisible();
    await expect(page.getByRole('button', { name: 'Delete photo' })).toHaveCount(0);
    await page.getByRole('button', { name: 'Next photo' }).click();
    await expect(page.getByText('Photo 2 of 3', { exact: true })).toBeVisible();
  });
});
