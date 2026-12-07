import { chromium } from '/opt/homebrew/lib/node_modules/playwright/index.mjs';
import { mkdirSync } from 'fs';
const [html, out, fps, secs, width] = process.argv.slice(2);
mkdirSync(out, { recursive: true });
const browser = await chromium.launch({ executablePath: '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome' });
const page = await browser.newPage({ viewport: { width: Number(width), height: 1400 }, deviceScaleFactor: 1, reducedMotion: 'no-preference' });
await page.goto('file://' + html);
await page.evaluate(() => document.fonts.ready);
const el = page.locator('figure.md');
await el.scrollIntoViewIfNeeded();
await el.evaluate(e => e.classList.add('in-view'));
await page.waitForTimeout(300);
const box = await el.boundingBox(); console.log(JSON.stringify(box));
const n = Math.round(fps * secs);
for (let i = 0; i < n; i++) {
  await el.evaluate((e, ms) => e.getAnimations({ subtree: true }).forEach(a => { a.pause(); a.currentTime = ms; }), i * 1000 / fps);
  await el.screenshot({ path: `${out}/${String(i).padStart(4, '0')}.png` });
}
await browser.close();
