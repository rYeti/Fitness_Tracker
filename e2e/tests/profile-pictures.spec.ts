import { mkdirSync, writeFileSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import type { Page } from '@playwright/test';
import {
  test, expect, signIn, waitForFlutterBoot, enableFlutterSemantics, TRAINER_CREDENTIALS,
} from '../fixtures/flutter';

const PICTURE = process.env.AVATAR_FILE
  || path.join(path.dirname(fileURLToPath(import.meta.url)), '..', 'fixtures', 'test-photo.jpg');

/**
 * Profile pictures in a real browser, against the seeded API and its local
 * object store: the trainee sets one through a real file chooser, a real
 * downscale and a real PUT, the trainer's console then fetches it for its
 * roster, and the trainee removes it again so the run leaves the seed as it
 * found it.
 *
 * A picture has no semantics of its own (the name beside it is what is read
 * out), so what is asserted is what the picture changes: the edit sheet offers
 * "Remove picture" only once there is one, and the console requests the object.
 * How it looks is for the screenshots (SHOT_DIR).
 *
 * Gated like the other signed-in specs. docs/profile-pictures.md.
 */
const AUDIT_ENABLED = !!process.env.AUDIT;

async function shot(page: Page, name: string): Promise<void> {
  if (!process.env.SHOT_DIR) return;
  await page.waitForTimeout(800);
  mkdirSync(process.env.SHOT_DIR, { recursive: true });
  writeFileSync(`${process.env.SHOT_DIR}/${name}.png`, await page.screenshot());
}

test.describe('Profile pictures', () => {
  test.skip(!AUDIT_ENABLED, 'set AUDIT=1 and run tools/seed-review-data.mjs first');

  test('a trainee sets a picture, the trainer\'s console shows it, and it can be removed', async ({ traineePage: page, browser }, info) => {
    test.setTimeout(300_000);
    await page.goto('/settings');
    await waitForFlutterBoot(page);
    await enableFlutterSemantics(page);
    await page.getByRole('button', { name: /Account Settings/ }).first().click({ timeout: 30_000 });

    const edit = page.getByRole('button', { name: 'Change profile picture' });
    const remove = page.getByText('Remove picture', { exact: true });
    await expect(edit).toBeVisible({ timeout: 30_000 });
    // Flutter merges the line into the header's group label.
    await expect(page.getByRole('group', { name: /Your trainer or your clients see this picture\./ })).toBeVisible();

    const choose = page.getByText('Choose from gallery', { exact: true });
    // Escape does not close a Flutter sheet in a browser; a click on its barrier does.
    const closeSheet = async () => {
      await page.mouse.click(8, 300);
      await expect(choose).toHaveCount(0);
    };
    /** Opens the sheet until it does, or does not, offer the removal. */
    const sheetOffersRemoval = (offered: boolean) => expect(async () => {
      if (await choose.count() > 0) await closeSheet();
      await edit.click({ timeout: 5_000 });
      await expect(choose).toBeVisible({ timeout: 5_000 });
      await expect(remove).toHaveCount(offered ? 1 : 0, { timeout: 2_000 });
    }).toPass({ timeout: 90_000 });

    // Set: the picker is a real file chooser on the web, and there is no camera.
    await sheetOffersRemoval(false);
    const chooser = page.waitForEvent('filechooser');
    await choose.click();
    await (await chooser).setFiles(PICTURE);

    // The sheet offers the removal only once the server has the picture.
    await sheetOffersRemoval(true);
    await closeSheet();
    await shot(page, `${info.project.name}-account-picture`);

    // The trainer: the console asks the store for the client's picture.
    const context = await browser.newContext({ viewport: page.viewportSize() ?? undefined });
    const console_ = await context.newPage();
    const fetched = console_.waitForResponse((r) => r.url().includes('avatar') && r.request().method() === 'GET' && r.ok(), { timeout: 120_000 });
    await console_.goto('/');
    await waitForFlutterBoot(console_);
    await enableFlutterSemantics(console_);
    await signIn(console_, TRAINER_CREDENTIALS);
    await fetched;
    await shot(console_, `${info.project.name}-console-roster`);
    await context.close();

    // Remove, behind its confirmation.
    await sheetOffersRemoval(true);
    await remove.click();
    await expect(page.getByText('Remove your profile picture?')).toBeVisible();
    await page.getByRole('button', { name: 'Remove', exact: true }).click();
    await sheetOffersRemoval(false);
  });
});
