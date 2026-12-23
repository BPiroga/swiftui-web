// Tier B: for every fixture with a golden, open the gallery page, read probe frames through the
// debug bridge and compare with frames.json; screenshot the canvas and report the pixel
// difference against image@2x.png. Frames must match exactly (Tier A parity); pixels are
// reported with a tolerance because text rasterisation differs per browser.
//   node tier-b.mjs http://127.0.0.1:8766/index.html [--filter layout/] [--out ../.build/tier-b] [--pixel-tolerance 0.02]
import { chromium, webkit, firefox } from 'playwright';
import { readFileSync, writeFileSync, mkdirSync, existsSync, readdirSync, statSync } from 'node:fs';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import { PNG } from 'pngjs';

const here = dirname(fileURLToPath(import.meta.url));
const root = join(here, '..');
const args = process.argv.slice(2);
const url = args.find(a => !a.startsWith('--'));
const opt = (name, def) => { const i = args.indexOf(name); return i >= 0 ? args[i + 1] : def; };
const filter = opt('--filter', '');
const out = opt('--out', join(root, '.build', 'tier-b'));
const browserName = opt('--browser', 'chromium');
// Firefox hints glyphs differently on macOS; its text fixtures land around 3.5 % differing pixels.
const pixelTolerance = Number(opt('--pixel-tolerance', browserName === 'firefox' ? 0.05 : 0.03));
// Browser font fallbacks (weights 300/900, rounded, serif, monospaced) legitimately differ from
// SF on macOS; those fixtures are held to a looser bound and listed as approximate.
// texteditor/basic: NSTextView sets SF tighter between letters and wider at spaces than SwiftUI's
// Text does, so its paragraph keeps one more word on the first line.
const approximate = ['uikit/label/fitting', 'uikit/stack/distribution', 'uikit/label/fonts', 'uikit/textview/looks', 'datepicker/looks', 'ios/datepicker/wheel', 'ios/representable/hostingsafearea-tabs', 'text/fit', 'uikit/label/wrapping', 'uikit/label/tabular', 'uikit/table/selfsizing', 'uikit/textview/basic', 'uikit/draw/text', 'text/system-fonts', 'button/styles', 'progress/indeterminate', 'splitview/basic', 'splitview/widths', 'splitview/three',
  'texteditor/basic', 'symboleffect/basic', 'unavailable/basic', 'unavailable/corners', 'ios/unavailable/basic'];
const frameCount = () => page.evaluate(() => window.__swiftuiwebDebug.frameCount());
// ios/symbol/ and ios/label/: the symbol table extrapolates iOS's 28 and 34 pt styles from the macOS sizes (within 1.5 pt),
// and a label row grows to its icon (Tier A's rule).
const listBacked = (name) => name.startsWith('ios/label/');
// ios/list/footer `header`: UIKit's header label measures "Header" a point wider than SwiftUI's Text (Tier A's rule).
// list/prominence `standardHeader`: Canvas2D measures "Standard" in the semibold subheadline half a point wider than CoreText.
const approximateProbes = { 'unavailable/corners': ["inList", "inNav", "listDescription", "listIcon", "listLabel", "listTitle", "navIcon", "navLabel", "navTitle", "plainDescription", "plainIcon", "plainLabel", "plainTitle"], 'unavailable/basic': ['titled', 'search', 'stack'], 'uikit/sheet/medium/present': ['presented', 'presentedLabel'], 'uikit/label/fonts': ['headlineAX5'], 'form/grouped': ['nested', 'nestedToggle'], 'dark/controls': ['bordered', 'buttons', 'checkOff', 'checkOn', 'checks', 'disabledButton', 'disabledField', 'emptyField', 'filledField', 'groupBox', 'inside', 'menuPicker', 'plain', 'progress', 'prominent', 'segmented', 'slider', 'stack', 'stepper', 'switchOff', 'switchOn', 'switches'], 'form/basic': ['button', 'field', 'form', 'picker', 'slider', 'stepper', 'text', 'toggle'], 'ios/list/footer': ['header'], 'list/prominence': ['standardHeader'],
  'textfield/formatted': ['int', 'double', 'percent', 'currency', 'formatter', 'fixedText', 'fixedEmpty', 'stack'],
  'text/markdown': ['code'] };   // Canvas2D's monospaced "code" is a point narrower than CoreText's
// The browser measures text on the half point, so iOS text widths and the positions that follow from them get 0.5.
// uikit/autolayout/baseline chains six labels sideways: Canvas2D's widths of "Hg" at six sizes differ from
// UILabel's by up to a point each on the CI runner and the errors add up along the row.
// text/fit: the scale search and the tightening are approximate (Docs/elements/Text.md, "Fitting").
const frameTolerance = (name, key, expected, id) => name === 'text/fit' ? Math.max(3, Math.abs(expected) * 0.1)
  : (approximateProbes[name] || []).includes(id) ? 2 : name.startsWith('ios/symbol/') ? 2 : listBacked(name) ? 3
  : name === 'uikit/autolayout/baseline' ? 2
  : name.startsWith('text/') && (key === 'width' || key === 'x') ? Math.max(0.5, Math.abs(expected) * 0.03)
  : (name.startsWith('ios/') || name.startsWith('uikit/')) && (key === 'width' || key === 'x') ? 0.5 : name === 'symbol/basic' ? 2 : name.startsWith('symbol/') ? 0.5 : 1e-6;
// Symbol fixtures draw open-icon stand-ins for SF Symbols: their frames are checked (the basic
// fixture's last row holds scaled sizes, allowed 2 pt like Tier A) and their pixels are not.
// A step whose pixels are skipped: uikit/nav/search-results/scroll shows iOS 26's blurred scroll
// edges under the collapsed bar and the toolbar, which UIKitWeb does not paint (Docs/todo.json uk-materials).
const stepFramesOnly = ['uikit/nav/search-results/scroll'];
const framesOnly = (name) => name.startsWith('symbol/') || name.startsWith('frameworks/') || name === 'effects/shadow-offset' || name === 'list/tint' || name === 'uikit/datepicker/wheels' || name === 'uikit/datepicker/countdown' || name === 'uikit/picker/basic' || name === 'uikit/picker/custom' || name === 'scroll/flash' || name === 'ios/nav/list-scroll';
mkdirSync(out, { recursive: true });

function goldens(dir, prefix = '') {
  const result = [];
  for (const entry of readdirSync(dir)) {
    const path = join(dir, entry);
    if (statSync(path).isDirectory()) {
      if (existsSync(join(path, 'frames.json'))) result.push(prefix + entry);
      else result.push(...goldens(path, prefix + entry + '/'));
    }
  }
  return result;
}

// Goldens recorded ahead of their implementation (Docs/elements/Text.md: height pressure) are skipped.
const pending = [];
const names = goldens(join(root, 'Fixtures', 'Goldens')).filter(n => n.startsWith(filter) && !pending.some(p => n.startsWith(p))).sort();
const engine = { chromium, webkit, firefox }[opt('--browser', 'chromium')];
const browser = await engine.launch();
const context = await browser.newContext({ deviceScaleFactor: 2, viewport: { width: 1280, height: 900 } });
const page = await context.newPage();
// `--throttle 4` slows the CPU as a CI runner would (Chromium only), to reproduce timing faults.
const throttle = Number(opt('--throttle', '0'));
if (throttle > 1 && browserName === 'chromium') {
  const session = await context.newCDPSession(page);
  await session.send('Emulation.setCPUThrottlingRate', { rate: throttle });
}
const errors = [];
// Every console message of the current fixture, printed when the fixture never paints.
let transcript = [];
page.on('pageerror', e => { errors.push('pageerror: ' + e.message); transcript.push('pageerror: ' + e.message); });
// The AsyncImage fixture loads an unreachable URL on purpose, and the VideoPlayer fixture's
// player has a file URL the page may not load; the browser's load failures are not errors of ours.
const expectedConsoleError = text => /never\.png|Failed to load resource|Not allowed to load local resource/.test(text);
page.on('console', m => { if (m.type() === 'error' && !expectedConsoleError(m.text())) errors.push('console: ' + m.text()); transcript.push(m.type() + ': ' + m.text()); });

let failures = 0;
const report = [];

// Probes Apple reports but nothing reproduces: a hidden tab's content keeps its stale frame.
// A collapsed sidebar in Apple's offscreen window keeps its frame and the detail its place.
const ignoredProbes = { 'ios/unavailable/basic': ['inList'], 'uikit/label/fonts': ['abel13', 'abel20', 'mono15', 'mono17'], 'ios/search/active/present': ['row-Apple', 'row-Banana', 'row-Cherry', 'row-Date', 'row-Elderberry'], 'ios/list/footer': ['footer', 'footer2'], 'ios/list/footer-header': ['footer'], 'ios/textfield/vertical': ['reserved', 'stack'],
  'ios/nav/list-scroll/row1': ['row0', 'row1', 'row2', 'row3', 'row4', 'row5', 'row6', 'row7', 'row8', 'row9', 'row10', 'row11', 'row12', 'row13', 'row14', 'row15', 'row16', 'row17', 'row18', 'row19'], 'ios/nav/list-scroll/row8': ['row0', 'row1', 'row2', 'row3', 'row4', 'row5', 'row6', 'row7', 'row8', 'row9', 'row10', 'row11', 'row12', 'row13', 'row14', 'row15', 'row16', 'row17', 'row18', 'row19'],
  'list/pinning': ['b1', 'b2', 'b3', 'b4', 'b5', 'b6'], 'list/pinning/scroll': ['a1', 'a2', 'a3', 'a4', 'a5', 'a6'], 'list/outline': ['dgFruits'], 'tabview/basic/second': ['first'], 'splitview/visibility': ['sidebar', 'row1', 'detail'], 'splitview/visibility/detailOnly': ['sidebar', 'row1', 'detail'],
  'table/sorting/byCount': ['name2', 'name3', 'count2', 'count3'] };
function compareFrames(name, frames, goldenFrames) {
  const mismatches = [];
  const ignored = ignoredProbes[name] || [];
  for (const [id, expected] of Object.entries(goldenFrames)) {
    if (ignored.includes(id)) continue;
    const actual = frames[id];
    if (!actual) { mismatches.push(`${id}: missing`); continue; }
    for (const key of ['x', 'y', 'width', 'height']) {
      if (Math.abs(actual[key] - expected[key]) > frameTolerance(name, key, expected[key], id)) { mismatches.push(`${id}.${key}: ${actual[key]} != ${expected[key]}`); }
    }
  }
  return mismatches;
}

// Screenshots the canvas at DPR 2 and returns the fraction of differing pixels vs the golden.
// Converts RGBA bytes in place from Display P3 to sRGB (the same transfer curve; a linear
// matrix between the primaries), clamping what sRGB cannot show.
function p3ToSRGB(data) {
  const decode = v => { v /= 255; return v <= 0.04045 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4); };
  const encode = v => { v = Math.min(1, Math.max(0, v)); return Math.round(255 * (v <= 0.0031308 ? v * 12.92 : 1.055 * Math.pow(v, 1 / 2.4) - 0.055)); };
  const lut = new Float64Array(256); for (let i = 0; i < 256; i++) lut[i] = decode(i);
  for (let i = 0; i < data.length; i += 4) {
    const r = lut[data[i]], g = lut[data[i + 1]], bl = lut[data[i + 2]];
    data[i] = encode(1.2249401 * r - 0.2249404 * g + 0.0000000 * bl);
    data[i + 1] = encode(-0.0420569 * r + 1.0420571 * g + 0.0000000 * bl);
    data[i + 2] = encode(-0.0196376 * r - 0.0786361 * g + 1.0982735 * bl);
  }
}

async function comparePixels(name, shotPath, goldenPng) {
  const canvas = page.locator('#app canvas');
  try { await canvas.screenshot({ path: shotPath, omitBackground: true }); }
  catch { await canvas.screenshot({ path: shotPath }); }   // Firefox: element screenshots cannot omit the background
  if (!existsSync(goldenPng)) return null;
  const a = PNG.sync.read(readFileSync(shotPath));
  const goldenBytes = readFileSync(goldenPng);
  const b = PNG.sync.read(goldenBytes);
  // The simulator's captures are tagged Display P3 (an iCCP chunk named kCGColorSpaceDisplayP3 that pngjs ignores): saturated
  // colours must come to sRGB before the compare, as CoreGraphics does for Tier C.
  if (goldenBytes.includes('DisplayP3')) p3ToSRGB(b.data);
  if (a.width !== b.width || a.height !== b.height) return `size ${a.width}x${a.height} vs ${b.width}x${b.height}`;
  let differing = 0;
  const diff = new PNG({ width: a.width, height: a.height });
  // Compare composited onto the window's colour: the goldens have a transparent background, and
  // an iPhone draws a black window behind a dark fixture (ios/dark/, uikit/dark/).
  const ground = name.startsWith('ios/dark/') || name.startsWith('uikit/dark/') ? 0 : 255;
  const over = (data, i, c) => { const alpha = data[i + 3] / 255; return Math.round(data[i + c] * alpha + ground * (1 - alpha)); };
  for (let i = 0; i < a.data.length; i += 4) {
    const d = Math.max(Math.abs(over(a.data, i, 0) - over(b.data, i, 0)), Math.abs(over(a.data, i, 1) - over(b.data, i, 1)),
                       Math.abs(over(a.data, i, 2) - over(b.data, i, 2)));
    const bad = d > 32;
    if (bad) differing++;
    diff.data[i] = bad ? 255 : a.data[i]; diff.data[i + 1] = bad ? 0 : a.data[i + 1]; diff.data[i + 2] = bad ? 0 : a.data[i + 2]; diff.data[i + 3] = bad ? 255 : Math.max(40, a.data[i + 3]);
  }
  writeFileSync(shotPath.replace(/\.png$/, '.diff.png'), PNG.sync.write(diff));
  return differing / (a.width * a.height);
}

// Catalog images and bundled fonts load asynchronously: wait until none is pending (a font
// that arrives lays the text out again on the next frame), then for the repaint.
async function settleImages() {
  const before = await frameCount();
  await page.waitForFunction(() => window.__swiftuiwebDebug.pendingImages() === 0, null, { timeout: 30000 });
  await page.evaluate(() => document.fonts.ready);
  await page.waitForFunction(b => window.__swiftuiwebDebug.pendingImages() === 0 && window.__swiftuiwebDebug.frameCount() >= b, before, { timeout: 10000 });
  await page.waitForTimeout(150);
}

// One comparison (the initial render, or the render after a behaviour step).
async function check(name, label, goldenFrames, goldenPng, shotPath) {
  await settleImages();
  // The gallery publishes the probe preference; the presented panels' frames (`window.<kind>`,
  // a macOS fixture that captures its windows) come from the scene's own probe frames.
  const frames = await page.evaluate(() => {
    const published = window.__galleryFrames || window.__swiftuiwebDebug.frames();
    const scene = window.__swiftuiwebDebug ? window.__swiftuiwebDebug.frames() : {};
    const merged = Object.assign({}, published);
    for (const key of Object.keys(scene)) if (key.startsWith('window.')) merged[key] = scene[key];
    return merged;
  });
  const mismatches = compareFrames(label, frames, goldenFrames);
  if (mismatches.length && process.env.TIER_B_VERBOSE) { console.log('   frames: ' + JSON.stringify(frames).slice(0, 400)); for (const line of transcript.slice(-12)) console.log('   ' + line.split('\n')[0].slice(0, 200)); }
  const skipped = framesOnly(name) || stepFramesOnly.includes(label);
  const pixelDiff = skipped ? 'skipped' : await comparePixels(name, shotPath, goldenPng);
  const pixelOK = skipped || (typeof pixelDiff === 'number' ? pixelDiff <= (approximate.includes(name) ? pixelTolerance * 3 : pixelTolerance) : false);
  const ok = mismatches.length === 0 && pixelOK;
  if (!ok) failures++;
  report.push({ name: label, frames: ok ? 'exact' : mismatches, pixelDiff, pixelOK });
  console.log(`${ok ? 'PASS' : 'FAIL'} ${label} frames=${ok ? 'exact' : mismatches.length + ' mismatches'} pixels=${typeof pixelDiff === 'number' ? (pixelDiff * 100).toFixed(2) + '%' : pixelDiff}${pixelOK ? '' : ' (over tolerance)'}`);
  for (const m of mismatches) console.log('   ' + m);
}

// The gallery's syntax highlighter comes from a CDN the fixtures do not need: answer it with an
// empty file so a slow or stalled CDN never holds a navigation (the WASI shim from jsdelivr is
// needed and stays).
await page.route('https://cdnjs.cloudflare.com/**', route => route.fulfill({ status: 200, contentType: route.request().url().endsWith('.css') ? 'text/css' : 'application/javascript', body: '' }));
// The first navigation fetches and compiles the debug wasm (80+ MB) through a single-threaded
// server, which took a CI runner more than Playwright's default 30 s: wait for the first frame,
// not the load event, with a generous budget for the first fixture.
// Later fixtures are selected in place, as a click on the gallery's list would (the URL is pushed
// and the popstate handler mounts the fixture on the same host), so the wasm loads once.
// Loads the page fresh on `name`; the first load fetches and compiles the wasm.
async function load(name, budget) {
  await page.goto(`${url}?fixture=${encodeURIComponent(name)}`, { waitUntil: 'commit', timeout: budget });
  await page.waitForFunction(() => window.__swiftuiwebDebug && window.__swiftuiwebDebug.frameCount() > 0, null, { timeout: budget });
}
// Selects `name` in place and waits for the gallery to publish its frames (a hung mount leaves
// them undefined even when a stale frame still paints).
async function select(name) {
  await page.evaluate(n => {
    history.pushState(null, '', '?fixture=' + encodeURIComponent(n));
    dispatchEvent(new PopStateEvent('popstate'));
  }, name);
  await page.waitForFunction(() => window.__galleryFrames !== undefined, null, { timeout: 60000 });
}
let firstLoad = true;
for (const name of names) {
  const goldenDir = join(root, 'Fixtures', 'Goldens', name);
  const golden = JSON.parse(readFileSync(join(goldenDir, 'frames.json'), 'utf8'));
  const started = Date.now();
  const base = join(out, name.replace(/\//g, '_'));
  transcript = [];
  try {
    if (firstLoad) {
      await load(name, 180000);
      console.log(`first fixture ready after ${((Date.now() - started) / 1000).toFixed(1)} s`);
      firstLoad = false;
    } else {
      await select(name);
    }
  } catch (e) {
    // The fixture never painted: report what the page said, keep its screenshot, and reload the
    // gallery so the following fixtures run on a fresh runtime.
    failures++;
    report.push({ name, frames: 'hung', pixels: null });
    console.log(`FAIL ${name}: no frame within ${((Date.now() - started) / 1000).toFixed(0)} s (${e.message.split('\n')[0]})`);
    const state = await page.evaluate(() => ({ frames: window.__swiftuiwebDebug ? window.__swiftuiwebDebug.frameCount() : 'no runtime', published: window.__galleryFrames !== undefined })).catch(err => ({ error: err.message }));
    console.log('   state: ' + JSON.stringify(state));
    for (const line of transcript.slice(-25)) console.log('   ' + line.split('\n')[0].slice(0, 300));
    await page.screenshot({ path: base + '.hung.png' }).catch(() => {});
    try { await load(names[0], 180000); } catch (err) { console.log('   reload failed: ' + err.message.split('\n')[0]); }
    continue;
  }
  await page.waitForTimeout(50);
  await check(name, name, golden.frames, join(goldenDir, 'image@2x.png'), base + '.png');

  // Behaviour steps: apply each through the gallery hook, wait for the repaint, compare again.
  const steps = golden.steps || [];
  const stepCount = await page.evaluate(() => window.__galleryStepCount || 0);
  if (stepCount !== steps.length) { failures++; console.log(`FAIL ${name}: gallery has ${stepCount} step(s), golden has ${steps.length}`); continue; }
  for (let i = 0; i < steps.length; i++) {
    const before = await frameCount();
    await page.evaluate(i => window.__galleryStep(i), i);
    // Wait for the repaint and for any animation the step started to settle (goldens hold end states).
    await page.waitForFunction(b => window.__swiftuiwebDebug.frameCount() > b && !(window.__swiftuiwebDebug.animating && window.__swiftuiwebDebug.animating()), before, { timeout: 10000 });
    await page.waitForTimeout(50);
    await check(name, `${name}/${steps[i].name}`, steps[i].frames, join(goldenDir, `step-${i + 1}@2x.png`), `${base}_step-${i + 1}.png`);
  }
}
writeFileSync(join(out, 'report.json'), JSON.stringify(report, null, 2));
if (errors.length) console.log(errors.join('\n'));
await browser.close();
console.log(`${report.length - failures}/${report.length} renders within tolerance across ${names.length} fixtures; pixel report in ${out}`);
process.exit(failures || errors.length ? 1 : 0);
