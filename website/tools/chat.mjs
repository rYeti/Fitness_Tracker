#!/usr/bin/env node
/**
 * Sends the demo conversation through the real apps, so it is end-to-end
 * encrypted the way every message is: Lena writes from the trainee app, Nina
 * replies from the console. Run once after demo-seed.mjs, before capture.mjs,
 * with the same browser profiles capture.mjs uses (website/tools/.profiles/).
 */
import { boot, signIn, settle, typeReliably, nav, profile } from './console.mjs';

const LENA = 'Bench felt good today, did 4 x 8 at 80. Shoulder was fine until the last set.';
const NINA = 'Good. Keep 80 kg next week and drop the last set if the shoulder pinches again.';

async function send(page, text) {
  await typeReliably(page.locator('textarea, input').last(), text);
  await page.getByRole('button', { name: /^(Send|Senden)/ }).first().click();
  await settle(page, 3000);
}

// Both devices publish their keys on sign-in; a message can only be encrypted
// to a device that has. So both sign in first, then Lena writes, then Nina.
const nina = await profile('nina.brandt', { viewport: { width: 1280, height: 800 }, locale: 'en-GB' });
const ninaPage = nina.pages()[0] ?? await nina.newPage();
await boot(ninaPage);
await signIn(ninaPage, 'nina.brandt');
await settle(ninaPage, 5000);

const lena = await profile('lena.hoffmann', { viewport: { width: 390, height: 844 }, locale: 'en-GB' });
const lenaPage = lena.pages()[0] ?? await lena.newPage();
await boot(lenaPage);
await signIn(lenaPage, 'lena.hoffmann');
await settle(lenaPage, 5000);
await lenaPage.getByRole('tab', { name: 'Profile' }).click();
await settle(lenaPage, 1500);
await lenaPage.getByRole('button', { name: /Your coach/ }).click();
await settle(lenaPage, 4000);
await send(lenaPage, LENA);
await lena.close();

await nav(ninaPage, /^Messages/).click();
await settle(ninaPage, 3000);
await ninaPage.getByRole('button', { name: /Lena Hoffmann/ }).first().click();
await settle(ninaPage, 4000);
await send(ninaPage, NINA);
await nina.close();
console.log('Sent the demo conversation.');
