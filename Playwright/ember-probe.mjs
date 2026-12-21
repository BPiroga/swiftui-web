// Ember (Apps/upstream/ember-hackernews, unmodified; decision 0021) in headless Chromium, the
// flow a user takes against the live Hacker News API: the first-launch onboarding (a
// fullScreenCover, seven steps to "Start Reading"), the Top feed from
// hacker-news.firebaseio.com (its rows with rank, title, host, points and author), the feed
// chips (New replaces the rows), a story's discussion (its comments from the API, through the
// app's HTMLRenderer), the story saved from the bar and listed under Saved (the BookmarkStore's
// JSON file through FileManager → localStorage), a search on hn.algolia.com from the Search
// tab's searchable field, the Settings screen (its cache size through the byte-count format),
// and a reload that skips the onboarding (UserDefaults) and keeps the bookmark.
//   node ember-probe.mjs http://127.0.0.1:8779/index.html?platform=ios [--out ../.build/apps/ember]
// Evidence goes to --out whatever happens: report.json (the tested commit, the app's pinned
// revision, every flow's outcome, the problems, `full_app_pass`), the screenshots, a trace.
// The story favicons come from icons.duckduckgo.com, which sends no CORS header: the browser
// refuses them (the console says so for each) and the app shows its globe fallback — the app's
// own path for a failed favicon, counted in `favicons_refused`, not a problem of the run.
import { chromium } from 'playwright';
import { mkdirSync, writeFileSync } from 'node:fs';
import { execSync } from 'node:child_process';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
const url = process.argv[2];
const outIndex = process.argv.indexOf('--out');
const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const out = outIndex > 0 ? process.argv[outIndex + 1] : join(root, '.build', 'apps', 'ember');
mkdirSync(out, { recursive: true });
const git = (args) => { try { return execSync(`git ${args}`, { cwd: root, encoding: 'utf8' }).trim(); } catch { return 'unknown'; } };
const dirty = git('status --porcelain --untracked-files=normal').split('\n').filter(Boolean);
const report = {
  app: 'Ember', upstream: 'https://github.com/DatanoiseTV/ember-hackernews',
  tested_commit: git('rev-parse HEAD'), working_tree: dirty.length ? `dirty: ${dirty.length} path(s) differ from the commit` : 'clean',
  working_tree_changes: dirty, app_pinned_revision: git('ls-files --stage Apps/upstream/ember-hackernews').split(/\s+/)[1] || 'unknown',
  browser: null, url, started: new Date().toISOString(),
  full_app_pass: false, flows: {}, problems: [], favicons_refused: 0, framed_site_errors: [], screenshots: [], trace: null,
  notes: ['Every flow talks to the live Hacker News API (hacker-news.firebaseio.com, hn.algolia.com): the titles and counts differ per run; the probe asserts shapes, not values.'],
};
let currentFlow = null;
const flow = (name, outcome, detail) => { report.flows[name] = { outcome, ...(detail ? { detail } : {}) }; };
const shot = async (name) => { const file = join(out, name + '.png'); try { await page.screenshot({ path: file }); report.screenshots.push(name + '.png'); } catch (e) { report.problems.push('screenshot ' + name + ': ' + e.message); } };
const browser = await chromium.launch();
report.browser = browser.version();
const context = await browser.newContext({ viewport: { width: 390, height: 844 }, hasTouch: true, isMobile: true });
await context.tracing.start({ screenshots: true, snapshots: false });
const page = await context.newPage();
const problems = report.problems;
const isFavicon = (text) => /icons\.duckduckgo\.com/.test(text) || /could not load image https:\/\/icons\.duckduckgo\.com/.test(text);
// A script error inside an article the reader sheet frames is that site's own bug (the live feed
// picks the article): it is counted, not failed. An error whose stack names our origin, or no
// origin at all, is the app's and fails the run.
const appOrigin = new URL(url).origin;
const isFramedSiteError = (stack) => {
  const origins = [...(stack || '').matchAll(/https?:\/\/[^/\s)]+/g)].map(m => m[0]);
  return origins.length > 0 && origins.every(o => o !== appOrigin);
};
// A framed article's minified script can throw a value with no stack at all (seen: "t"), so
// nothing names its origin. While a page of another origin is framed, such an error is counted
// as that site's; with none framed, it is the app's.
const framesAnotherSite = () => page.frames().some(f => /^https?:/.test(f.url()) && !f.url().startsWith(appOrigin));
page.on('pageerror', e => {
  const stackless = !/https?:\/\//.test(e.stack || '');
  if (stackless && framesAnotherSite()) { report.framed_site_errors.push('stackless while a site was framed: ' + e.message); return; }
  if (isFramedSiteError(e.stack)) { report.framed_site_errors.push(e.message + ' ' + (e.stack || '').split('\n').slice(1, 3).join(' <- ')); return; }
  problems.push('pageerror: ' + e.message + ' ' + (e.stack || '').split('\n').slice(1, 6).join(' <- '));
});
page.on('console', m => {
  const text = m.text();
  if (m.type() !== 'error') return;
  if (isFavicon(text)) { report.favicons_refused++; return; }
  if (/net::ERR_FAILED|Failed to load resource/.test(text) && !/firebaseio|algolia/.test(text)) { report.favicons_refused++; return; }
  // A site refusing to be framed is the site's choice (the reader sheet's Open link is the way out).
  if (/Refused to (display|frame) |X-Frame-Options|frame-ancestors|allow-scripts and allow-same-origin/.test(text)) return;
  // A framed article's own Content-Security-Policy refusing its own tracker ("Refused to connect to
  // '<url>'") is that site's, even when the message carries no source: the quoted URL is another
  // origin and a site is framed. The app's own feeds (firebaseio, algolia) still fail the run.
  // A message whose source names the app (or one of its blob: workers) stays the app's.
  const source = m.location()?.url || '';
  const fromApp = source.startsWith(appOrigin) || source.startsWith('blob:');
  const refused = text.match(/^Refused to connect to '([^']+)'/);
  if (refused && !fromApp && framesAnotherSite() && !/firebaseio|algolia/.test(refused[1])) {
    let origin = '';
    try { origin = new URL(refused[1]).origin; } catch {}
    if (origin && origin !== appOrigin) { report.framed_site_errors.push('console: ' + text.slice(0, 200)); return; }
  }
  // A framed article's own script logging an error (its stack, or the message's source, names
  // only other origins) is that site's, as for page errors above.
  if ((/\n\s+at /.test(text) && isFramedSiteError(text)) || (source && !source.startsWith(appOrigin) && !source.startsWith('blob:') && isFramedSiteError(source))) {
    report.framed_site_errors.push('console: ' + text.slice(0, 200)); return;
  }
  problems.push('console: ' + text.slice(0, 300));
});
// The painted texts, each with its font family and position. The display list does not escape
// quotes, so a live title with a `"` in it is matched greedily up to the font that follows it.
const drawn = () => page.evaluate(() => window.__swiftuiwebDebug.displayList().filter(c => c.startsWith('drawText')).map(c => {
  const m = c.match(/^drawText\("(.*)" (\S+) [\d.]+ w\d+ at ([-\d.]+),([-\d.]+)/);
  return m ? { text: m[1], font: m[2], x: +m[3], y: +m[4] } : { text: c.match(/"([^"]*)"/)?.[1] ?? c, font: '?', x: 0, y: 0 };
}));
const texts = async () => (await drawn()).map(d => d.text);
// A layout of the discussion's comment thread takes seconds (sw-perf: nested stacks), so
// each poll waits out a frame in flight.
const settle = async (ready, tries = 60) => { let t = await texts(); for (let i = 0; i < tries && !ready(t); i++) { await page.waitForTimeout(250); t = await texts(); } return t; };
const expect = (condition, message) => { if (!condition) { problems.push(message); if (currentFlow) report.flows[currentFlow] = { outcome: 'failed', detail: message }; } };
const FLOWS = ['launch', 'onboarding', 'dark-mode', 'feed', 'feed-chips', 'story-detail', 'reader-sheet', 'more-menu', 'save-story', 'saved-list', 'search', 'settings', 'sign-in-sheet', 'persists-after-reload'];
for (const f of FLOWS) flow(f, 'not-run');
const begin = (name) => { currentFlow = name; flow(name, 'passed'); };
const tapText = async (text, dx = 10, dy = -6) => {
  const hit = (await drawn()).find(d => d.text === text);
  if (!hit) { problems.push(`no painted text "${text}"`); return false; }
  await page.touchscreen.tap(hit.x + dx, hit.y + dy);
  return true;
};
const tap = async (label, which = 'first') => {
  const box = await page.locator(`[aria-label="${label}"]`)[which]().boundingBox();
  if (!box) { problems.push(`no element labelled "${label}"`); return false; }
  await page.touchscreen.tap(box.x + box.width / 2, box.y + box.height / 2);
  return true;
};
const loaded = async () => {
  await page.waitForFunction(() => window.__swiftuiwebDebug && window.__swiftuiwebDebug.frameCount() > 0, null, { timeout: 180000 });
  await page.waitForTimeout(300);
};
// A story row: its rank, then a title, a host, points and an author (the texts between two ranks).
const dark = (p) => p[0] < 40 && p[1] < 40 && p[2] < 40;
// Whether the background of a region is dark: most of a grid of samples around (x, y) that fall
// clear of every painted text and image. A sample on a glyph or a thumbnail says nothing about
// the background (the live feed's titles differ run to run: white headline glyphs over a dark
// feed once left 7 of 15 fixed samples dark, #341, and black glyphs over a light one could pass
// it). Text spans are estimated from the display list: the baseline, the font size and a
// generous 0.62 em per character.
const sampleGrid = (x, y) => { const points = []; for (let dy = -30; dy <= 30; dy += 10) for (let dx = -120; dx <= 120; dx += 20) points.push([x + dx, y + dy]); return points; };
const backgroundSamples = (x, y) => page.evaluate((points) => {
  const covers = [];
  for (const c of window.__swiftuiwebDebug.displayList()) {
    let m = c.match(/^drawText\("((?:[^"\\]|\\.)*)" \S+ ([\d.]+) w\d+ at ([-\d.]+),([-\d.]+)/);
    if (m) { const size = +m[2], left = +m[3], base = +m[4]; covers.push([left - 2, base - size * 1.05 - 2, left + [...m[1]].length * size * 0.62 + 2, base + size * 0.35 + 2]); continue; }
    m = c.match(/^drawImage\(\S+ @[\d.]+x \(([-\d.]+), ([-\d.]+), ([-\d.]+), ([-\d.]+)\)/);
    if (m) covers.push([+m[1] - 2, +m[2] - 2, +m[1] + +m[3] + 2, +m[2] + +m[4] + 2]);
  }
  const canvas = document.querySelector('canvas'); const scale = canvas.width / canvas.clientWidth; const ctx = canvas.getContext('2d');
  return points.filter(([px, py]) => !covers.some(([l, t, r, b]) => px >= l && px <= r && py >= t && py <= b))
    .map(([px, py]) => { const d = ctx.getImageData(Math.round(px * scale), Math.round(py * scale), 1, 1).data; return [px, py, d[0], d[1], d[2]]; });
}, sampleGrid(x, y));
// At least 10 background samples (of 91, over the same 240 by 60 pt region as the old 15) are
// needed to judge; fewer reads as not dark, and the failure detail says how many there were.
const mostlyDark = async (x, y) => { const s = await backgroundSamples(x, y); const n = s.filter(p => dark(p.slice(2))).length; return s.length >= 10 && n * 2 > s.length; };
const frames = () => page.evaluate(() => Array.from(document.querySelectorAll('iframe')).map(f => ({ src: f.src, width: Math.round(f.getBoundingClientRect().width), height: Math.round(f.getBoundingClientRect().height), open: (f.parentElement.querySelector('a[target="_blank"]') || {}).href || null })));
const idle = async () => { for (let i = 0; i < 40; i++) { const a = await page.evaluate(() => window.__swiftuiwebDebug.frameCount()); await page.waitForTimeout(300); if (a === await page.evaluate(() => window.__swiftuiwebDebug.frameCount())) return; } };
const control = async (label) => { const box = await page.locator(`[aria-label="${label}"]`).first().boundingBox().catch(() => null); return box; };
const rows = (t) => { const ranks = []; for (let i = 0; i < t.length; i++) if (/^\d+$/.test(t[i]) && +t[i] >= 1 && +t[i] <= 30 && (ranks.length === 0 || +t[i] === ranks[ranks.length - 1].rank + 1)) ranks.push({ rank: +t[i], index: i }); return ranks; };
// A row's title: its first text with a letter after the rank (the thumbnail is a lone symbol
// glyph and the points, comments and age come after the title). Short headlines ("What?") count.
const titleIn = (tokens) => tokens.find(s => /\p{L}/u.test(s));
// The first row's title in a painted text list, or undefined while fewer than two rows show.
const firstRowTitle = (t) => { const r = rows(t); return r.length > 1 ? titleIn(t.slice(r[0].index + 1, r[1].index)) : undefined; };
const finish = async () => {
  report.finished = new Date().toISOString();
  try { await context.tracing.stop({ path: join(out, 'trace.zip') }); report.trace = 'trace.zip'; } catch (e) { problems.push('trace: ' + e.message); }
  report.full_app_pass = Object.values(report.flows).every(f => f.outcome === 'passed') && problems.length === 0;
  writeFileSync(join(out, 'report.json'), JSON.stringify(report, null, 2) + '\n');
  console.log(JSON.stringify({ full_app_pass: report.full_app_pass, flows: report.flows, problems: report.problems, favicons_refused: report.favicons_refused, framed_site_errors: report.framed_site_errors }, null, 2));
  await browser.close();
  process.exit(report.full_app_pass ? 0 : 1);
};
process.on('uncaughtException', async (e) => { problems.push('uncaught: ' + e.message); if (currentFlow) flow(currentFlow, 'failed', e.message); await finish(); });
process.on('unhandledRejection', async (e) => { problems.push('unhandled: ' + (e && e.message || e)); if (currentFlow) flow(currentFlow, 'failed', String(e && e.message || e)); await finish(); });

// The Top feed's id list is held until Dark has been picked and the cover has turned dark, so
// the feed's first page always lands after the pick: the order that leaves the feed light now
// and then when the live API answers late (PRs 65, 90, 144, 271). Both orders must paint dark;
// this makes the rarer one the order every run checks.
let releaseTopStories;
const topStoriesHeld = new Promise(resolve => { releaseTopStories = resolve; });
let topStoriesWaited = 0;
await page.route(/hacker-news\.firebaseio\.com\/v0\/topstories\.json/, async route => { topStoriesWaited++; await topStoriesHeld; await route.continue(); });
begin('launch');
await page.goto(url, { waitUntil: 'commit', timeout: 180000 });
await loaded();
let shown = await settle(t => t.includes('Welcome to Ember'));
expect(shown.includes('Welcome to Ember') && shown.includes('Continue'), 'the first launch did not present the onboarding cover: ' + JSON.stringify(shown.slice(0, 20)));
await shot('1-onboarding');

begin('onboarding');
let steps = 0;
let coverDark = false;
// How many story rows the feed behind the cover had painted when Dark was picked (the feed's
// first page can land before or after the pick: one order may be what leaves it light).
let rowsAtDark = -1;
for (let i = 0; i < 10; i++) {
  const t = await texts();
  const button = t.includes('Start Reading') ? 'Start Reading' : t.includes('Continue') ? 'Continue' : null;
  if (!button) break;
  await tapText(button);
  steps++;
  await page.waitForTimeout(500);
  if (steps === 1) {
    // The appearance step: Dark applies at once, to the cover itself (the app sets
    // `overrideUserInterfaceStyle` on the scene's windows; the cover follows the window).
    await settle(t => t.includes('Choose your look'), 20);
    await idle();
    rowsAtDark = rows(await texts()).length;
    await tapText('Dark', 0, -20);
    // Polled: the scheme change repaints the cover on a later frame, which a busy runner can
    // take past a fixed wait (the feed after it was dark when one look at 800 ms missed it).
    for (let i = 0; i < 20 && !coverDark; i++) { await page.waitForTimeout(200); coverDark = await mostlyDark(195, 600); }
    await shot('1b-dark-cover');
    // Whether the hold was exercised: a green run says something about the order only when the
    // Top request was actually held at the pick (and no rows were painted yet).
    const ordering = topStoriesWaited > 0 && rowsAtDark === 0 ? 'exercised (the feed landed after Dark)' : 'NOT exercised (no Top request was held at the pick)';
    console.log(`dark picked with ${rowsAtDark} story rows painted, ${topStoriesWaited} Top request(s) held until now: ordering ${ordering}`);
    report.notes.push(`the feed-after-Dark ordering was ${ordering}`);
    releaseTopStories();
  }
  if (button === 'Start Reading') break;
}
releaseTopStories();
shown = await settle(t => !t.includes('Welcome to Ember') && !t.includes('Start Reading') && t.includes('Top'));
expect(steps === 7, `the onboarding took ${steps} taps, not 7`);
expect(!shown.includes('Continue') && shown.includes('Top') && shown.includes('New'), 'the feed did not appear after "Start Reading": ' + JSON.stringify(shown.slice(0, 20)));

begin('dark-mode');
expect(coverDark, 'picking Dark on the appearance step did not darken the onboarding cover');
await settle(t => rows(t).length >= 3, 100);
// Polled as the cover is: the rows' text can reach the page a frame before their dark paint does
// on a busy runner. A late paint is written down (so a slow one shows), only a feed that stays
// light fails.
let feedDark = false, feedLooks = 0;
for (; feedLooks < 20 && !feedDark; feedLooks++) { if (feedLooks) await page.waitForTimeout(200); feedDark = await mostlyDark(195, 560); }
if (feedDark && feedLooks > 1) report.notes.push(`the feed painted dark on look ${feedLooks} (about ${(feedLooks - 1) * 200} ms after its rows appeared)`);
// A light feed says what it painted, as the screenshot can't be read from the log: the 15
// samples' colours, the first fills in the display list (the window's and the list's
// backgrounds), and whether the feed had rows when Dark was picked.
let darkDetail = '';
if (!feedDark) {
  await shot('2-feed-not-dark');
  const background = await backgroundSamples(195, 560);
  const samples = [`${background.filter(p => dark(p.slice(2))).length}/${background.length} background samples dark:`, ...background.map(p => `${p[0]},${p[1]}=${p.slice(2).join('.')}`)];
  const fills = await page.evaluate(() => window.__swiftuiwebDebug.displayList().filter(c => /^fill(Rect|RRect|Path)/.test(c)).slice(0, 8).map(c => c.slice(0, 120)));
  darkDetail = `; rows when Dark was picked: ${rowsAtDark}; samples ${samples.join(' ')}; first fills ${JSON.stringify(fills)}`;
}
expect(feedDark, 'the feed is not dark after Dark was picked in the onboarding (4 s after its rows appeared)' + darkDetail);

begin('feed');
shown = await settle(t => rows(t).length >= 5, 100);
let feedRows = rows(shown);
expect(feedRows.length >= 5, 'fewer than five story rows after the Top feed loaded: ' + JSON.stringify(shown.slice(0, 30)));
const firstTitle = firstRowTitle(shown);
expect(!!firstTitle, 'the first row has no title text');
// The title is the first row's first text after its rank and thumbnail (a symbol is a lone
// glyph with no letter or digit), read from the same painted list as its font.
const detail = await drawn();
const detailRows = rows(detail.map(d => d.text));
const firstRow = detailRows.length > 1 ? detail.slice(detailRows[0].index + 1, detailRows[1].index) : [];
const titleEntry = firstRow.find(d => /[\p{L}\p{N}]/u.test(d.text));
const titleFont = titleEntry?.font;
expect(titleFont === 'Inter', `the story title ${JSON.stringify(titleEntry?.text)} is drawn in ${titleFont}, not the app's Inter (the bundled font through Font.custom); the row: ${JSON.stringify(firstRow.slice(0, 8).map(d => [d.text.slice(0, 40), d.font]))}`);
expect(shown.some(s => /^\d+[hmd]$/.test(s)), 'no relative age ("3h") in the rows');
expect(shown.includes('Stories') && shown.includes('Search') && shown.includes('Saved') && shown.includes('Settings'), 'the tab bar does not list the four tabs');
await shot('2-feed');

begin('feed-chips');
await tapText('New', 0, 0);
shown = await settle(t => { const title = firstRowTitle(t); return rows(t).length >= 3 && title !== undefined && title !== firstTitle; }, 100);
feedRows = rows(shown);
const newTitle = firstRowTitle(shown);
expect(feedRows.length >= 3 && newTitle && newTitle !== firstTitle, 'the New chip did not replace the rows: ' + JSON.stringify(shown.slice(0, 24)));
await shot('3-new-feed');
await tapText('Top', 0, 0);
shown = await settle(t => rows(t).length >= 3 && firstRowTitle(t) === firstTitle, 100);
feedRows = rows(shown);

begin('story-detail');
// Open a story that links an article (its row shows the site's host after the title): an Ask HN
// or other text post at the top has no "Read article" and no Open Link, which the next flows need.
const rowTokens = (i) => shown.slice(feedRows[i].index + 1, feedRows[i + 1]?.index ?? shown.length);
const titleOf = (i) => titleIn(rowTokens(i));
const linked = [0, 1, 2, 3].filter(i => i < feedRows.length).find(i => {
  const t = rowTokens(i); const at = t.indexOf(titleOf(i));
  return t.slice(at + 1).some(s => /^[a-z0-9-]+(\.[a-z0-9-]+)+$/i.test(s));
});
const openTitle = titleOf(linked ?? 0);
await tapText(openTitle, 40, 4);
shown = await settle(t => !t.includes('Top') && t.length > 12, 120);
await page.waitForTimeout(1500);
shown = await texts();
expect(shown.some(s => s.startsWith(openTitle.slice(0, 12))), 'the discussion did not show the story title: ' + JSON.stringify(shown.slice(0, 20)));
expect(await page.locator('[aria-label="Save story"]').count() > 0, 'the discussion bar has no Save button (an icon button, by its accessibility label)');
expect(shown.includes('Comments') || shown.some(s => /^\d+$/.test(s)), 'the discussion did not show its comments header: ' + JSON.stringify(shown.slice(0, 20)));
await shot('4-discussion');

begin('reader-sheet');
// "Read article" presents the in-app browser (SFSafariViewController over a WKWebView): the
// host's frame at the web view, the Open link over its corner (most news sites refuse to be
// framed), and Done closes the sheet.
const read = await page.locator('[aria-label^="Read article"]').first().boundingBox().catch(() => null);
if (read) await page.touchscreen.tap(read.x + read.width / 2, read.y + read.height / 2); else problems.push('the discussion has no "Read article" button');
shown = await settle(t => t.includes('Done'), 40);
await page.waitForTimeout(1500);
let hosted = await frames();
expect(hosted.length === 1 && /^https?:/.test(hosted[0].src) && hosted[0].height > 400, 'the reader sheet shows no frame for the article: ' + JSON.stringify(hosted));
expect(hosted[0] && hosted[0].open === hosted[0].src, 'the reader frame has no Open link to the article: ' + JSON.stringify(hosted));
await shot('4b-reader');
await tapText('Done');
shown = await settle(t => !t.includes('Done'), 40);
expect(!shown.includes('Done') && (await frames()).length === 0, 'Done did not close the reader sheet');

begin('more-menu');
await tap('More actions');
shown = await settle(t => t.includes('Copy Link'), 20);
expect(shown.includes('Open Link') && shown.includes('Copy Link') && (shown.includes('Mark as Read') || shown.includes('Mark as Unread')), 'the More menu does not show its items\' titles: ' + JSON.stringify(shown.slice(-8)));
await shot('4c-more-menu');
await page.touchscreen.tap(30, 500);
shown = await settle(t => !t.includes('Copy Link'), 20);

begin('save-story');
await tap('Save story');
let removeCount = 0;
for (let i = 0; i < 20 && removeCount === 0; i++) { await page.waitForTimeout(250); removeCount = await page.locator('[aria-label="Remove"]').count(); }
expect(removeCount > 0, 'the save button did not turn into Remove (its accessibility label after the toggle)');
await shot('5-saved');
await tap('Back');
shown = await settle(t => t.includes('Top') && rows(t).length >= 3, 60);

begin('saved-list');
await tapText('Saved', 0, -10);
shown = await settle(t => t.includes('Saved') && t.some(s => s.startsWith(openTitle.slice(0, 12))), 60);
expect(shown.some(s => s.startsWith(openTitle.slice(0, 12))), 'the Saved tab does not list the saved story: ' + JSON.stringify(shown.slice(0, 20)));
await shot('6-saved-list');

begin('search');
await tapText('Search', 0, -10);
shown = await settle(t => t.includes('Search stories and discussions') || t.includes('Search'), 60);
const field = await page.locator('input[type="search"], input[type="text"], [role="searchbox"]').first().boundingBox().catch(() => null);
if (field) await page.touchscreen.tap(field.x + field.width / 2, field.y + field.height / 2);
else await tapText('Search stories and discussions', 20, 0);
await page.waitForTimeout(300);
await page.keyboard.type('swift');
await page.keyboard.press('Enter');
shown = await settle(t => t.includes('swift') && rows(t).length === 0 && t.filter(s => s.length > 12).length >= 4, 120);
expect(shown.includes('swift'), 'the query was not typed into the search field');
expect(shown.filter(s => s.length > 12).length >= 4, 'no search results arrived from hn.algolia.com: ' + JSON.stringify(shown.slice(0, 24)));
await shot('7-search');

begin('settings');
await tapText('Settings', 0, -10);
shown = await settle(t => t.includes('Appearance') && t.includes('Reading'), 60);
expect(shown.includes('Appearance') && shown.includes('Reading') && shown.includes('Default Feed'), 'the Settings screen did not show its sections: ' + JSON.stringify(shown.slice(0, 30)));
await shot('8-settings');
// The Data section is below the fold: scroll the list to it.
for (let i = 0; i < 6 && !(await texts()).includes('Offline Cache'); i++) { await page.mouse.move(195, 500); await page.mouse.wheel(0, 400); await page.waitForTimeout(300); }
shown = await settle(t => t.includes('Offline Cache'), 20);
expect(shown.includes('Offline Cache'), 'the Data section did not scroll into view: ' + JSON.stringify(shown.slice(0, 30)));
expect(shown.some(s => /^(Zero KB|[\d.,]+ (bytes|KB|MB))$/.test(s)), 'the cache size is not a byte count: ' + JSON.stringify(shown.filter(s => /KB|MB|bytes/.test(s))));
await shot('8b-settings-data');

begin('sign-in-sheet');
// Account Features on, then Sign In: the sheet holds Hacker News's login page in the host's
// frame with the Open link (HN refuses framing; its session is cross-origin, so the account
// features themselves stay out of reach on a static origin — decision 0021).
for (let i = 0; i < 8; i++) { const box = await control('Account Features'); if (box && box.y > 80 && box.y < 700) break; await page.mouse.move(195, 500); await page.mouse.wheel(0, box && box.y <= 80 ? -250 : 250); await page.waitForTimeout(300); }
await idle();
const account = await control('Account Features');
expect(!!account, 'the Account Features switch is not on screen');
if (account) {
  await page.touchscreen.tap(account.x + account.width - 25, account.y + account.height / 2);
  let signIn = null;
  for (let i = 0; i < 20 && !signIn; i++) { await page.waitForTimeout(250); signIn = await page.locator('[aria-label="Sign In"]').first().boundingBox().catch(() => null); }
  await shot('8c-account');
  const checked = await page.locator('[aria-label="Account Features"]').first().getAttribute('aria-checked').catch(() => null);
  expect(!!signIn, `turning Account Features on did not show the Sign In button (switch at ${JSON.stringify(account)}, checked ${checked}, labels ${JSON.stringify(await page.evaluate(() => Array.from(document.querySelectorAll('[aria-label]')).map(e => e.getAttribute('aria-label').slice(0, 24)).slice(10, 40)))})`);
  if (signIn) {
    await page.touchscreen.tap(signIn.x + signIn.width / 2, signIn.y + signIn.height / 2);
    shown = await settle(t => t.includes('Sign in to Hacker News'), 40);
    await page.waitForTimeout(1500);
    hosted = await frames();
    expect(hosted.length === 1 && /news\.ycombinator\.com\/login/.test(hosted[0].src) && hosted[0].open === hosted[0].src, 'the sign-in sheet shows no frame of the login page with its Open link: ' + JSON.stringify(hosted));
    await shot('8c-sign-in');
    await tapText('Done');
    shown = await settle(t => !t.includes('Sign in to Hacker News'), 40);
    expect(!shown.includes('Sign in to Hacker News'), 'Done did not close the sign-in sheet');
  }
}

begin('persists-after-reload');
await page.reload({ waitUntil: 'commit' });
await loaded();
shown = await settle(t => t.includes('Top') && rows(t).length >= 3, 100);
expect(!shown.includes('Welcome to Ember'), 'the onboarding came back after a reload (UserDefaults not kept)');
await tapText('Saved', 0, -10);
shown = await settle(t => t.some(s => s.startsWith(openTitle.slice(0, 12))), 60);
expect(shown.some(s => s.startsWith(openTitle.slice(0, 12))), 'the bookmark did not survive a reload: ' + JSON.stringify(shown.slice(0, 20)));
await shot('9-after-reload');
await finish();
