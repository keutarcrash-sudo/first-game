// Real "one wave together" scenario: host + 1 guest (Chromium + Playwright).
// Env: BASE_URL (served web export), EVIDENCE (retained screenshots folder).
// Reads the "[coop] tick ..." console lines (every 2 s on both sides; the host line also carries
// `guests=<peer>:<x>,<y>` = where the host sees each guest hero). Phases: 0 combat, 1 build,
// 2 card choice, 4 world map.
const { chromium } = require('playwright');
const path = require('path');
const fs = require('fs');

const BASE_URL = process.env.BASE_URL || 'http://localhost:8080/index.html';
const EVIDENCE = process.env.EVIDENCE || path.join(__dirname, '..', '..', 'production', 'qa', 'evidence');
fs.mkdirSync(EVIDENCE, { recursive: true });
const VIEW = { width: 1280, height: 900 };

// Click coordinates (CSS px), 2-player lobby.
const START_COOP = [639, 544];
const CHOICE_CREATE = [639, 394];
const CHOICE_CODE = [524, 458];
const CHOICE_JOIN = [716, 458];
const HOST = { hero: [535, 339], ready: [640, 403], launch: [640, 694] };
const GUEST = { hero: [535, 375], ready: [640, 439] };
const MAP_GO = [1090, 830]; // "C'EST PARTI !" on the world map

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
let failures = 0;
function check(ok, label) {
  console.log((ok ? 'PASS ' : 'FAIL ') + label);
  if (!ok) failures++;
}

async function open(browser, name) {
  const ctx = await browser.newContext({ viewport: VIEW, deviceScaleFactor: 2 });
  const page = await ctx.newPage();
  page.name = name;
  page.logs = [];
  page.ticks = [];
  page.on('console', (m) => {
    const t = m.text();
    if (!t.includes('[coop]')) return;
    page.logs.push(t);
    const k = /tick heroes=(\d+) enemies=(\d+) coins=(\d+) towers=(\d+) phase=(\d+) wave=(\d+)(?: guests=(\S*))?/.exec(t);
    if (k) {
      const g = (k[7] || '').split(';').filter(Boolean)[0];
      const gp = g ? g.split(':')[1].split(',').map(Number) : null;
      page.ticks.push({ t: Date.now(), enemies: +k[2], phase: +k[5], wave: +k[6], guest: gp });
    }
    if (!t.includes('tick')) console.log(`[${name}] ${t}`);
  });
  await page.goto(BASE_URL);
  return page;
}
const click = (p, [x, y]) => p.mouse.click(x, y);
async function waitUntil(fn, timeout = 90000) {
  const t0 = Date.now();
  while (Date.now() - t0 < timeout) {
    if (fn()) return true;
    await sleep(200);
  }
  return false;
}
const waitLog = (page, re, timeout) => waitUntil(() => page.logs.some((l) => re.test(l)), timeout);
const last = (p) => p.ticks[p.ticks.length - 1];
const waitPhase = (p, ph, timeout) => waitUntil(() => p.ticks.length && last(p).phase === ph, timeout);
const shot = (p, name) => p.screenshot({ path: path.join(EVIDENCE, `coop-etape2a-${name}.png`), timeout: 120000 });

(async () => {
  const browser = await chromium.launch({ args: ['--use-gl=swiftshader', '--enable-unsafe-swiftshader'] });
  const host = await open(browser, 'hote');
  const guest = await open(browser, 'invite');
  await sleep(15000);

  for (const p of [host, guest]) await click(p, START_COOP);
  await waitLog(host, /view=choice/);
  await click(host, CHOICE_CREATE);
  check(await waitLog(host, /view=lobby code=\w{4} players=1/), 'host creates a game');
  const code = /code=(\w{4})/.exec(host.logs.find((l) => /view=lobby/.test(l)))[1];
  await click(guest, CHOICE_CODE);
  await guest.keyboard.type(code);
  await click(guest, CHOICE_JOIN);
  check(await waitLog(guest, /view=lobby/), 'guest joins the room');
  await sleep(3000);
  await click(host, HOST.hero); await click(guest, GUEST.hero);
  await sleep(1000);
  await click(host, HOST.ready); await click(guest, GUEST.ready);
  check(await waitLog(host, /state players=2 mode=\w+ ready=2/, 10000), 'both players ready');
  await click(host, HOST.launch);
  check(await waitLog(host, /view=launched/, 20000) && await waitLog(guest, /view=launched/, 20000), 'both see view=launched');

  // The game starts on the world map (phase 4) for the host; the guest waits.
  check(await waitPhase(host, 4, 30000) && await waitPhase(guest, 4, 30000), 'both start on the world map phase');
  await sleep(1500);
  await shot(guest, 'invite-carte-du-monde');
  await click(host, MAP_GO);
  check(await waitPhase(host, 1, 30000) && await waitPhase(guest, 1, 30000), 'both reach the build phase');
  await sleep(2500);
  await shot(guest, 'invite-preparation');

  // Host launches the wave.
  await host.keyboard.press('Space');
  check(await waitPhase(host, 0, 15000) && await waitPhase(guest, 0, 15000), 'both enter combat');

  // Guest holds D: its hero moves on the host.
  await sleep(3000);
  await guest.mouse.move(900, 450); // keep the focus on the canvas and aim away from the hero
  const before = last(host).guest;
  // Held 3 s rather than 1 s: with software rendering the game can run at a few frames per second,
  // so the hero covers only a fraction of its 260 px/s (about 35 to 70 px per held second were seen).
  await guest.keyboard.down('d');
  await sleep(3000);
  await guest.keyboard.up('d');
  await sleep(2500);
  await waitUntil(() => { const g = last(host).guest; return before && g && g[0] - before[0] > 20; }, 8000);
  const after = last(host).guest;
  console.log('guest hero on host before/after', before, after);
  check(before && after && after[0] - before[0] > 20, 'guest hero moved right as seen by the host (> 20 px)');

  // Combat: wait for enemies on the guest, compare with the host.
  check(await waitUntil(() => last(guest).enemies > 0 && last(host).enemies > 0, 40000), 'both sides see enemies in combat');
  // Background tab: a hidden tab stops its game loop while the browser keeps queueing the network
  // messages. Chromium headless does not throttle hidden tabs (and the CDP "frozen" lifecycle state did
  // nothing visible here), so the same thing is made by blocking the guest page's main thread for 4 s.
  // The guest must notice the gap and resync with the host.
  const resyncsBefore = guest.logs.filter((l) => /resync requested/.test(l)).length;
  await guest.evaluate(() => { const t0 = Date.now(); while (Date.now() - t0 < 4000) { /* busy */ } });
  const resynced = await waitUntil(() => guest.logs.filter((l) => /resync requested/.test(l)).length > resyncsBefore, 15000);
  check(resynced, 'guest requests a resync after being frozen for 4 s');
  check(await waitLog(host, /resync peer=\d+/, 5000), 'host answers the resync');
  const tAfter = Date.now();
  check(await waitUntil(() => guest.ticks.length && last(guest).t > tAfter, 8000), 'guest keeps ticking after the resync');
  console.log('guest logs around the freeze:', guest.logs.filter((l) => /resync|silent|session lost/.test(l)));
  await sleep(1500);
  await shot(host, 'hote-combat');
  await shot(guest, 'invite-combat');
  let maxDiff = 0; let sampled = 0; let guestSaw = 0;
  const tEnd = Date.now() + 40000;
  while (Date.now() < tEnd && last(host).phase === 0) {
    const h = last(host); const g = last(guest);
    if (h.enemies > 0 || g.enemies > 0) {
      sampled++;
      if (g.enemies > 0) guestSaw++;
      maxDiff = Math.max(maxDiff, Math.abs(h.enemies - g.enemies));
    }
    await sleep(2000);
  }
  console.log(`enemy samples=${sampled} guestSawEnemies=${guestSaw} maxDiff=${maxDiff}`);
  check(guestSaw > 0, 'guest counts enemies > 0 during combat');
  check(sampled > 0 && maxDiff <= 2, 'enemy counts match within +-2 during combat');

  // End of the wave: both change phase together.
  check(await waitUntil(() => last(host).phase !== 0, 60000), 'host leaves combat (wave over)');
  const hostPhase = last(host).phase;
  check(await waitUntil(() => last(guest).phase === hostPhase, 6000), `guest follows to phase ${hostPhase}`);
  await sleep(1500);
  await shot(guest, 'invite-fin-de-vague');
  await shot(host, 'hote-fin-de-vague');

  // After launch the signaling server may go away without ending the game: not tested here (unit check).
  await browser.close();
  console.log(failures === 0 ? 'WAVE TOGETHER OK' : `WAVE TOGETHER FAIL (${failures})`);
  process.exit(failures === 0 ? 0 : 1);
})().catch((e) => { console.error(e); process.exit(2); });
