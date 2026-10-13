import { mkdirSync, writeFileSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import type { Page } from '@playwright/test';
import { test, expect, waitForFlutterBoot, enableFlutterSemantics } from '../fixtures/flutter';

const TEST_PHOTO = path.join(path.dirname(fileURLToPath(import.meta.url)), '..', 'fixtures', 'test-photo.jpg');

/**
 * The trainee's Progress photos screen in a real browser, against the seeded
 * API and its local object store: the list, an add that goes through a real
 * file chooser, a real downscale and two real PUTs, and a delete that must
 * remove the photo again so the run leaves the seed as it found it.
 *
 * What only a browser can show: the PUT must not carry a Content-Length header
 * (the Fetch API forbids it, docs/chat-attachments.md §15), and the objects
 * must be readable back through the presigned URLs the list hands out.
 *
 * Gated like the other signed-in specs. docs/trainer-progress-photos.md.
 */
const AUDIT_ENABLED = !!process.env.AUDIT;

async function openScreen(page: Page): Promise<void> {
  await page.goto('/progress-photos');
  await waitForFlutterBoot(page);
  await enableFlutterSemantics(page);
}

test.describe('Progress photos (trainee)', () => {
  test.skip(!AUDIT_ENABLED, 'set AUDIT=1 and run tools/seed-review-data.mjs first');

  test('lists, adds and deletes a photo', async ({ traineePage: page }, info) => {
    test.setTimeout(240_000);
    await openScreen(page);

    const tiles = page.getByRole('button', { name: /^Progress photo from .* Open$/ });
    await expect(tiles).toHaveCount(3, { timeout: 60_000 });

    if (process.env.SHOT_DIR) {
      await page.waitForTimeout(800);
      mkdirSync(process.env.SHOT_DIR, { recursive: true });
      writeFileSync(`${process.env.SHOT_DIR}/${info.project.name}-trainee-photos.png`, await page.screenshot());
    }

    // Add: the picker is a real file chooser on the web.
    const chooser = page.waitForEvent('filechooser');
    await page.getByRole('button', { name: 'Add photo' }).click();
    await (await chooser).setFiles(TEST_PHOTO);
    await expect(tiles).toHaveCount(4, { timeout: 60_000 });

    // The newest is the one just added; delete it behind its confirmation.
    await tiles.first().click();
    await expect(page.getByText('Photo 1 of 4', { exact: true })).toBeVisible();
    await page.getByRole('button', { name: 'Delete photo' }).click();
    await expect(page.getByText(/deletes the photo for good/)).toBeVisible();
    await page.getByRole('button', { name: 'Delete', exact: true }).click();
    await expect(page.getByText('Photo 1 of 3', { exact: true })).toBeVisible({ timeout: 30_000 });

    await page.getByRole('button', { name: /^(Back|Zurück)$/ }).first().click();
    await expect(tiles).toHaveCount(3, { timeout: 30_000 });
  });
});
