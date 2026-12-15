// Real 3-browser coop lobby scenario (Chromium + Playwright).
// Env: BASE_URL (served web export), EVIDENCE (output folder for retained screenshots).
// The game draws into a canvas: clicks are by coordinates (viewport 1280x900,
// layout measured at 3 players) and state is read from the "[coop] ..." console lines.
const { chromium } = require('playwright');
const path = require('path');
const fs = require('fs');

const BASE_URL = process.env.BASE_URL || 'http://localhost:8080/index.html';
const EVIDENCE = process.env.EVIDENCE || path.join(__dirname, '..', '..', 'production', 'qa', 'evidence');
fs.mkdirSync(EVIDENCE, { recursive: true });
const VIEW = { width: 1280, height: 900 };

// Click coordinates (CSS px).
const START_COOP = [639, 544];
const CHOICE_CREATE = [639, 394];
const CHOICE_CODE = [524, 458];
const CHOICE_JOIN = [716, 458];
const HOST = { hero: [535, 339], ready: [640, 403], mode: [640, 579], launch: [640, 694] };
const GUEST = { hero: [535, 375], ready: [640, 439] };

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
let failures = 0;
function check(ok, label) {
  console.log((ok ? 'PASS ' : 'FAIL ') + label);
  if (!ok) failures++;
}

// Pages whose screenshots are retained run at deviceScaleFactor 2; the others at 1
// (4 pages at 2x are too heavy for software rendering).
async function open(browser, name, dsf = 2) {
  const ctx = await browser.newContext({ viewport: VIEW, deviceScaleFactor: dsf });
  const page = await ctx.newPage();
  page.name = name;
  page.logs = [];
  page.on('console', (m) => {
    const t = m.text();
    if (t.includes('[coop]')) { page.logs.push(t); console.log(`[${name}] ${t}`); }
  });
  await page.goto(BASE_URL);
  return page;
}
const click = (p, [x, y]) => p.mouse.click(x, y);
async function waitLog(page, re, timeout = 90000) {
  const t0 = Date.now();
  while (Date.now() - t0 < timeout) {
    if (page.logs.some((l) => re.test(l))) return true;
    await sleep(250);
  }
  return false;
}
const shot = (p, name) => p.screenshot({ path: path.join(EVIDENCE, `coop-etape1-${name}.png`), timeout: 120000 });

(async () => {
  const browser = await chromium.launch({ args: ['--use-gl=swiftshader', '--enable-unsafe-swiftshader'] });
  const host = await open(browser, 'hote');
  const g1 = await open(browser, 'invite1');
  const g2 = await open(browser, 'invite2', 1);
  await sleep(15000); // wasm load + start menu

  await shot(host, 'menu-depart');
  for (const p of [host, g1, g2]) await click(p, START_COOP);
  check(await waitLog(host, /view=choice/), 'menu -> Coop opens the choice view');

  await click(host, CHOICE_CREATE);
  check(await waitLog(host, /view=lobby code=\w{4} players=1/), 'host creates a game and sees the lobby');
  const code = /code=(\w{4})/.exec(host.logs.find((l) => /view=lobby/.test(l)))[1];
  console.log('room code', code);

  for (const g of [g1, g2]) {
    await click(g, CHOICE_CODE);
    await g.keyboard.type(code.toLowerCase());
    await click(g, CHOICE_JOIN);
    check(await waitLog(g, /view=lobby/), `${g.name} joins via WebRTC (code typed in lowercase)`);
  }
  await sleep(3000);

  // 4th player (opened late to keep the load of software rendering down): room is full.
  const g3 = await open(browser, 'invite3');
  await sleep(20000);
  await click(g3, START_COOP);
  await waitLog(g3, /view=choice/);
  await click(g3, CHOICE_CODE);
  await g3.keyboard.type(code);
  await click(g3, CHOICE_JOIN);
  check(await waitLog(g3, /error=Partie pleine/), '4th player gets "Partie pleine"');
  await sleep(500);
  await shot(g3, 'partie-pleine');

  // Heroes (two Archers allowed) and ready.
  await click(host, HOST.hero); await click(g1, GUEST.hero); await click(g2, GUEST.hero);
  await sleep(1500);
  await click(host, HOST.ready); await click(g1, GUEST.ready); await click(g2, GUEST.ready);
  await sleep(1500);

  // Host picks "Democrachie" in the mode dropdown.
  await click(host, HOST.mode);
  await sleep(800);
  await click(host, [HOST.mode[0], HOST.mode[1] + 64]); // popup: 2nd item sits 64 px below the dropdown
  await sleep(1500);
  check(await waitLog(g1, /state players=3 mode=democrachie ready=3/, 10000), 'guest receives mode=democrachie with 3 players, all ready');
  check(await waitLog(host, /state players=3 mode=democrachie ready=3/, 10000), 'host state shows mode=democrachie, 3 ready');
  await shot(host, 'salon-hote-3-joueurs');
  await shot(g1, 'salon-invite');

  await click(host, HOST.launch);
  const launched = await Promise.all([host, g1, g2].map((p) => waitLog(p, /view=launched/, 20000)));
  check(launched.every(Boolean), 'all 3 players start the game ([coop] view=launched)');
  await sleep(1000);
  await shot(g1, 'partie-lancee'); // the game (guest mode) now fills the window

  // Host leaves: guests see the message.
  await host.context().close();
  const left = await Promise.all([g1, g2].map((p) => waitLog(p, /session lost: L'hôte a quitté la partie/, 90000)));
  check(left.every(Boolean), 'guests see "L\'hôte a quitté la partie"');
  await sleep(500);
  await shot(g1, 'hote-parti');

  await browser.close();
  console.log(failures === 0 ? 'THREE_BROWSERS OK' : `THREE_BROWSERS FAIL (${failures})`);
  process.exit(failures === 0 ? 0 : 1);
})().catch((e) => { console.error(e); process.exit(2); });
