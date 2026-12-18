// Gallery code probe: the fixtures' code is fetched apart from the module
// (assets/fixture-sources.txt); the code pane shows the selected fixture's declaration once it
// lands, and its whole file with the declaration marked in the file mode.
//   node gallery-code-probe.mjs http://127.0.0.1:8767/index.html
import { chromium } from 'playwright';
const url = process.argv[2] || 'http://127.0.0.1:8767/index.html';
const browser = await chromium.launch();
const page = await browser.newPage({ viewport: { width: 1200, height: 800 } });
page.on('pageerror', e => console.error('page error', e));
await page.goto(`${url}?fixture=${encodeURIComponent('probe/asyncimage')}`, { timeout: 120000 });
await page.waitForFunction(() => window.__swiftuiwebDebug && window.__swiftuiwebDebug.frameCount() > 0, null, { timeout: 120000 });
let failures = 0;
const check = (name, ok) => { console.log((ok ? 'PASS ' : 'FAIL ') + name); if (!ok) failures++; };
await page.waitForFunction(() => document.getElementById('code').textContent.includes('probe/asyncimage'), null, { timeout: 30000 }).catch(() => {});
const declaration = await page.evaluate(() => document.getElementById('code').textContent);
check('the declaration shows once the code lands', declaration.includes('probe/asyncimage') && declaration.includes('Fixture('));
check('the file and line are named', /\.swift:\d+$/.test(await page.evaluate(() => document.getElementById('codefile').textContent)));
await page.click('button[data-mode="file"]');
const file = await page.evaluate(() => ({ text: document.getElementById('code').textContent, band: !document.getElementById('band').hidden }));
check('the file mode shows the whole file, the declaration marked', file.text.length > declaration.length && file.text.includes('import ') && file.band);
await page.goto(`${url}?fixture=${encodeURIComponent('textfield/steps')}`, { timeout: 120000 });
await page.waitForFunction(() => document.getElementById('code').textContent.includes('textfield/steps'), null, { timeout: 30000 }).catch(() => {});
check('another fixture shows its own code', (await page.evaluate(() => document.getElementById('code').textContent)).includes('textfield/steps'));
await browser.close();
console.log(failures === 0 ? 'gallery code probe: all passed' : `gallery code probe: ${failures} failed`);
process.exit(failures === 0 ? 0 : 1);
