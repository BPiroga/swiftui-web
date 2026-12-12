// Preloaded (node --import, through a `node` on PATH) by CI's browser job on every runner: the
// pages PackageToJS builds import the WASI shim from jsdelivr, so a CDN that stalls or won't
// resolve (as it did on GitHub's macOS runners on 2026-12-12) left every probe waiting for a
// first frame. Each browser context this folder's scripts open answers those requests from the
// copy npm installed here, the same version, so CI no longer depends on the CDN. A request for
// another version, or a file the package doesn't have, still goes to the network.
import path from 'node:path';
import { readFile } from 'node:fs/promises';
import { createRequire } from 'node:module';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const script = process.argv[1] ? path.resolve(process.argv[1]) : '';
if (script.includes(`${path.sep}Playwright${path.sep}`)) {
  // Probes a runner starts with process.execPath skip CI's node on PATH, so they get this
  // preload through NODE_OPTIONS, which children inherit.
  const own = `--import=${import.meta.url}`;
  if (!(process.env.NODE_OPTIONS ?? '').includes(own)) {
    process.env.NODE_OPTIONS = `${process.env.NODE_OPTIONS ?? ''} ${own}`.trim();
  }
  try {
    const require = createRequire(path.join(here, 'package.json'));
    // The package exports only its entry (dist/index.js), not its package.json.
    const dist = path.dirname(require.resolve('@bjorn3/browser_wasi_shim'));
    const { version } = JSON.parse(await readFile(path.join(dist, '..', 'package.json'), 'utf8'));
    const prefix = `https://cdn.jsdelivr.net/npm/@bjorn3/browser_wasi_shim@${version}/`;
    const serve = async (route) => {
      const rest = route.request().url().slice(prefix.length).split(/[?#]/)[0];
      // `+esm` is the package's entry; its relative imports (`./wasi.js`) land beside it.
      const file = rest === '+esm' ? 'index.js' : rest;
      if (!/^[A-Za-z0-9_.-]+\.js$/.test(file) || file.startsWith('.')) return route.fallback();
      let body;
      try {
        body = await readFile(path.join(dist, file));
      } catch {
        return route.fallback();
      }
      return route.fulfill({
        status: 200, body, contentType: 'application/javascript',
        headers: { 'access-control-allow-origin': '*' },
      });
    };
    const withShim = async (context) => {
      await context.route(`${prefix}**`, serve);
      return context;
    };
    const { chromium } = await import('playwright');
    const launch = chromium.launch.bind(chromium);
    const launchPersistentContext = chromium.launchPersistentContext.bind(chromium);
    chromium.launch = async (options) => {
      const browser = await launch(options);
      const newContext = browser.newContext.bind(browser);
      browser.newContext = async (o) => withShim(await newContext(o));
      // `browser.newPage` makes its own context; route that one before the page navigates.
      browser.newPage = async (o) => (await browser.newContext(o)).newPage();
      return browser;
    };
    chromium.launchPersistentContext = async (dir, options) => withShim(await launchPersistentContext(dir, options));
  } catch {
    // No Playwright or no shim package here (a script run before npm install): nothing to change.
  }
}
