// node render.mjs <html> <outdir> <fps> <seconds> [only-times...]: frames of a CSS animation
import { chromium } from '/opt/homebrew/lib/node_modules/playwright/index.mjs';
import { mkdirSync } from 'fs';
const [html, out, fps, secs, ...only] = process.argv.slice(2);
mkdirSync(out, { recursive: true });
const browser = await chromium.launch({ executablePath: '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome' });
const page = await browser.newPage({ viewport: { width: 1920, height: 1080 }, deviceScaleFactor: 1 });
await page.goto('file://' + html);
await page.evaluate(() => document.fonts.ready);
const times = only.length ? only.map(Number) : Array.from({ length: Math.round(fps * secs) }, (_, i) => i / fps);
for (const [i, t] of times.entries()) {
  await page.evaluate(ms => document.getAnimations().forEach(a => { a.pause(); a.currentTime = ms; }), t * 1000);
  await page.screenshot({ path: `${out}/${only.length ? 't' + t : String(i).padStart(5, '0')}.png` });
}
await browser.close();
