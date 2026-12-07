import { chromium } from '/opt/homebrew/lib/node_modules/playwright/index.mjs';
const dir = process.argv[2];
const sizes = { p: [660, 1434], i: [1032, 1376], m: [1440, 900] };
const ids = ['p1','p2','p3','p4','i1','i2','i3','m1','m2','m3','m4'];
const b = await chromium.launch({ executablePath: '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome' });
for (const id of ids) {
  const [w, h] = sizes[id[0]];
  const pg = await b.newPage({ viewport: { width: w, height: h }, deviceScaleFactor: 2 });
  await pg.goto('file://' + dir + '/frames.html');
  await pg.evaluate(x => document.getElementById(x).classList.add('on'), id);
  await pg.waitForLoadState('networkidle');
  await pg.screenshot({ path: `${dir}/out/${id}.png` });
  await pg.close();
}
await b.close();
