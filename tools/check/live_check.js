// used by live_check.sh: node live_check.js <url> <out folder> <name>   (name "start" plays the opening by touch)
const { chromium, devices } = require('playwright');
(async () => {
  const [url, out, name] = process.argv.slice(2);
  const t0 = Date.now(), log = m => console.log(((Date.now() - t0) / 1000 | 0) + 's', m);
  const browser = await chromium.launch({ args: ['--use-gl=swiftshader', '--enable-unsafe-swiftshader'] });
  const page = await (await browser.newContext({ ...devices['Pixel 7 landscape'] })).newPage();
  // Phones and tablets let one shader read 16 pictures; the test browser allows 32. Be as strict as they are: refuse to link anything
  // bigger, the way their drivers do (29 Dec 2026: the rover's ground used 17 and was black on a tablet, and no test saw it).
  await page.addInitScript(() => {
    const P = WebGL2RenderingContext.prototype, link = P.linkProgram, get = P.getParameter, S = new Set([0x8B5E, 0x8B5F, 0x8B60, 0x8B62, 0x8DC1, 0x8DC4, 0x8DC5, 0x8DCA, 0x8DCB, 0x8DCC, 0x8DCF, 0x8DD2, 0x8DD3, 0x8DD4, 0x8DD7]);
    P.getParameter = function (k) { const v = get.call(this, k); return k === 0x8872 ? Math.min(16, v) : k === 0x8B4D ? Math.min(32, v) : v; };
    P.linkProgram = function (p) {
      link.call(this, p);
      if (!this.getProgramParameter(p, 0x8B82)) return;
      let n = 0;
      for (let i = this.getProgramParameter(p, 0x8B86) - 1; i >= 0; i--) { const u = this.getActiveUniform(p, i); if (S.has(u.type)) n += u.size; }
      if (n > 16) { console.log('PHONE LIMIT: a shader reads ' + n + ' pictures, phones allow 16: not drawn'); for (const sh of this.getAttachedShaders(p)) this.detachShader(p, sh); link.call(this, p); }
    };
  });
  page.on('pageerror', e => log('PAGE ERROR ' + e.message.slice(0, 200)));
  page.on('console', m => { if (/SCRIPT ERROR|abort|PHONE LIMIT/i.test(m.text())) log('CONSOLE ' + m.text().slice(0, 200)); });
  await page.goto(url, { waitUntil: 'commit' });
  await page.waitForFunction(() => { const s = document.querySelector('#status'); return !s || ['hidden'].includes(getComputedStyle(s).visibility) || getComputedStyle(s).display === 'none'; }, null, { timeout: 120000, polling: 1000 });
  log('game started'); await page.waitForTimeout(5000);
  // the 16:9 game sits in the middle of the wider phone screen; taps are given as fractions of the game picture
  const k = 2265 / page.viewportSize().width;
  const shot = async n => { await page.screenshot({ path: `${out}/${name}-${n}.png`, timeout: 60000 }); log('still ' + n); };
  const tap = async (x, y, wait) => { await page.touchscreen.tap((293 + x * 1680) / k, y * 945 / k); await page.waitForTimeout(wait); };
  if (name !== 'start') { for (let i = 1; i <= 3; i++) { await shot(i); if (i < 3) await page.waitForTimeout(8000); } }
  else {
    await shot('title'); await tap(0.19, 0.57, 5000);                 // NEW CAREER
    await tap(0.573, 0.643, 5000); await tap(0.845, 0.915, 6000);      // CORE, then on to the intro
    await shot('intro'); await tap(0.93, 0.09, 12000); await shot('crew');   // Skip
    await tap(0.87, 0.83, 4000); await tap(0.845, 0.915, 15000); await shot('starport');   // Skip tutorial, LAUNCH CAREER
    await tap(0.47, 0.75, 7000); await shot('walk');                   // tap the floor
  }
  await browser.close();
})();
