// Renders each screen at its fixed size, 2x, into cook/stills/<round>/
import { chromium } from '/tmp/chr/node_modules/playwright-core/index.mjs';
import fs from 'node:fs'; import path from 'node:path';
const [screens, out] = process.argv.slice(2);
const shots = { 'Main.html': ['S01', 390, 844], 'Library.html': ['S02', 390, 844], 'Flight.html': ['S03', 390, 844], 'CarPlay.html': ['S04', 800, 480] };
fs.mkdirSync(out, { recursive: true });
const browser = await chromium.launch({ executablePath: '/tmp/chromium', args: ['--no-sandbox', '--headless=new', '--disable-gpu'] });
for (const [file, [id, w, h]] of Object.entries(shots)) {
  const p = path.join(screens, file); if (!fs.existsSync(p)) continue;
  const page = await browser.newPage({ viewport: { width: w, height: h }, deviceScaleFactor: 2 });
  page.on('pageerror', e => console.log(file, 'error', e.message));
  await page.goto('file://' + path.resolve(p)); await page.waitForTimeout(500);
  await page.screenshot({ path: path.join(out, id + '.png') }); await page.close(); console.log('rendered', id);
}
await browser.close();
