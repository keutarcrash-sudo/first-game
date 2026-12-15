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
  // Instant capture: right after the game's own frame callback the WebGL canvas can still be read, whereas a
  // regular screenshot takes seconds with software rendering (an effect lasts well under one).
  await page.addInitScript(() => {
    const raf = window.requestAnimationFrame.bind(window);
    window.__want = false; window.__grabbed = null;
    window.requestAnimationFrame = (cb) => raf((t) => {
      cb(t);
      if (window.__want) {
        window.__want = false;
        const c = document.querySelector('canvas');
        if (c) window.__grabbed = c.toDataURL('image/png');
      }
    });
  });
  page.name = name;
  page.got = { hit: 0, fx: 0 };
  page.logs = [];
  page.ticks = [];
  page.on('console', (m) => {
    const t = m.text();
    if (!t.includes('[coop]')) return;
    const got = /\[coop\] got (hit|fx)/.exec(t);
    if (got) { page.got[got[1]] = Date.now(); return; }
    page.logs.push(t);
    const k = /tick heroes=(\d+) enemies=(\d+) coins=(\d+) towers=(\d+) phase=(\d+) wave=(\d+)(?: guests=(\S*))?(?: fx=(\d+) hits=(\d+) casts=(\d+))?(?: designated=(-?\d+))?/.exec(t);
    if (k) {
      const g = (k[7] || '').split(';').filter(Boolean)[0];
      const gp = g ? g.split(':')[1].split(',').map(Number) : null;
      page.ticks.push({ t: Date.now(), enemies: +k[2], phase: +k[5], wave: +k[6], guest: gp,
        fx: +(k[8] || 0), hits: +(k[9] || 0), casts: +(k[10] || 0), designated: k[11] === undefined ? null : +k[11] });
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
async function waitUntilFast(fn, timeout) {
  const t0 = Date.now();
  while (Date.now() - t0 < timeout) {
    if (fn()) return true;
    await sleep(20);
  }
  return false;
}
// Saves the canvas as read at the game's next frame (full resolution: scale 2) as the retained capture `name`.
async function grab(page, name) {
  await page.evaluate(() => { window.__grabbed = null; window.__want = true; });
  const ok = await (async () => {
    for (let i = 0; i < 100; i++) {
      const d = await page.evaluate(() => window.__grabbed);
      if (d) { fs.writeFileSync(path.join(EVIDENCE, `coop-etape${name}.png`), Buffer.from(d.split(',')[1], 'base64')); return true; }
      await sleep(30);
    }
    return false;
  })();
  if (!ok) console.log('grab failed for', name);
  return ok;
}
const waitLog = (page, re, timeout) => waitUntil(() => page.logs.some((l) => re.test(l)), timeout);
const last = (p) => p.ticks[p.ticks.length - 1];
const waitPhase = (p, ph, timeout) => waitUntil(() => p.ticks.length && last(p).phase === ph, timeout);
// The step 2a captures stay as committed: a rerun writes them to the temp folder, not to the evidence folder.
const SCRATCH = process.env.OUT || require('os').tmpdir();
const shot = (p, name) => p.screenshot({ path: path.join(SCRATCH, `coop-etape2a-${name}.png`), timeout: 120000 });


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

  // Combat: wait for enemies on the guest, compare with the host.
  check(await waitUntil(() => last(guest).enemies > 0 && last(host).enemies > 0, 40000), 'both sides see enemies in combat');
  let maxDiff = 0; let sampled = 0; let guestSaw = 0;
  const sampler = setInterval(() => {
    const h = last(host); const g = last(guest);
    if (h.phase === 0 && g.phase === 0 && (h.enemies > 0 || g.enemies > 0)) {
      // The two tick lines come from independent 2 s timers: compare the host's with the guest tick(s) logged
      // within 1.2 s of it (kills in between are not a mismatch), keeping the closest count.
      const near = guest.ticks.filter((k) => Math.abs(k.t - h.t) <= 1200 && k.phase === 0);
      const diff = Math.min(...(near.length ? near : [g]).map((k) => Math.abs(h.enemies - k.enemies)));
      sampled++;
      if (g.enemies > 0) guestSaw++;
      maxDiff = Math.max(maxDiff, diff);
    }
  }, 2000);
  // ---- Step 2b: skills and effects, still in the same combat ----------------------------------------
  // The path (so the enemies) differs from one run to the next and their screen positions are not in the
  // console: each attempt takes a capture (CSS scale) and `find_enemy.py` locates a lime goblin on it.
  const { execFileSync } = require('child_process');
  const tmp = path.join(require('os').tmpdir(), `coop-find-${process.pid}.png`);
  async function findEnemy(p) {
    await p.screenshot({ path: tmp, scale: 'css', timeout: 120000 });
    const out = execFileSync('python3', ['-I', path.join(__dirname, 'find_enemy.py'), tmp]).toString().trim();
    return out ? out.split(' ').map(Number) : null;
  }
  const combat = () => last(host).phase === 0 && last(guest).phase === 0;
  const countLogs = (p, re) => p.logs.filter((l) => re.test(l)).length;
  const okCasts = () => countLogs(host, /cast peer=\d+ slot=primary ok=true/);

  // (c) Guest right click = its primary skill, cast by the host; its hits come back as damage numbers.
  const castsBefore = okCasts();
  const guestCastsBefore = last(guest).casts; const guestHitsBefore = last(guest).hits;
  // A regular screenshot takes a moment with software rendering and an effect lasts well under a second:
  // each capture is started the instant the counter proving the effect moves (polled every 20 ms).
  const quick = (fn, timeout) => waitUntilFast(fn, timeout);
  let castShot = false;
  // Damage numbers: whenever the host's next hit reaches the guest, a capture is started at once (in the background).
  const hitArm = Date.now();
  const hitWatch = quick(() => guest.got.hit > hitArm, 45000).then(async (ok) => { if (!ok) return false; await sleep(120); return grab(guest, '2b-invite-chiffres-degats'); }); // 120 ms: the number has appeared and not yet faded
  for (let i = 0; i < 25 && combat() && !castShot; i++) {
    const at = (await findEnemy(guest)) || [900, 450]; // aimed at an enemy so that the hit comes back as a number
    const ok0 = okCasts(); const castArm = Date.now();
    await guest.mouse.click(at[0], at[1], { button: 'right' });
    // The capture is taken when the host's effect for that cast reaches the guest (else 0.1 s after the click).
    if (!await quick(() => guest.got.fx > castArm, 1500)) await sleep(100);
    await sleep(60); // the arrow copy is then in flight, away from the hero
    const frame = await grab(guest, '2b-invite-lance-competence');
    if (await quick(() => okCasts() > ok0, 2000)) castShot = frame;
  }
  // (d) Host right click: its skill effects reach the guest (fx=).
  const guestFxBefore = last(guest).fx;
  let fxShot = false;
  for (let i = 0; i < 20 && combat() && !fxShot; i++) {
    const at = [900, 450];
    const fxArm = Date.now();
    await host.mouse.click(at[0], at[1], { button: 'right' });
    if (await quick(() => guest.got.fx > fxArm, 3000)) fxShot = await grab(guest, '2b-invite-voit-competence-hote');
    if (!fxShot) await sleep(4200); // the primary skill recharges for about 4 s
  }
  await waitUntil(() => last(guest).fx > guestFxBefore, 4500); // the counter shows on the next 2 s tick line
  console.log(`guest fx ${guestFxBefore} -> ${last(guest).fx}`);
  check(last(guest).fx > guestFxBefore, 'guest fx= counter grows after the host casts');
  // (b) Guest left click on an enemy designates it: the host's tick line carries the enemy id.
  let designated = false;
  for (let i = 0; i < 25 && combat() && !designated; i++) {
    const at = await findEnemy(guest);
    if (!at) { await sleep(500); continue; }
    await guest.mouse.click(at[0], at[1]);
    designated = await waitUntil(() => last(host).designated > 0, 2600);
  }
  console.log('host designated enemy id', last(host).designated);
  check(designated, 'host sees designated=<enemy id> after the guest left click on an enemy');
  if (designated) {
    await grab(host, '2b-hote-ennemi-designe');
    await grab(guest, '2b-invite-ennemi-designe');
  }

  // No hit came back from the casts (an arrow can miss a walking enemy): the guest holds its fire on one
  // (a held left button shoots), which the host resolves and sends back as hits as well.
  for (let i = 0; i < 4 && combat() && !guest.got.hit; i++) {
    const at = await findEnemy(guest);
    if (!at) { await sleep(500); continue; }
    await guest.mouse.move(at[0], at[1]);
    await guest.mouse.down();
    await sleep(1800);
    await guest.mouse.up();
  }
  await Promise.race([hitWatch, sleep(8000)]);
  console.log(`host ok casts ${castsBefore} -> ${okCasts()}; guest casts ${guestCastsBefore} -> ${last(guest).casts}, hits ${guestHitsBefore} -> ${last(guest).hits}`);
  check(okCasts() > castsBefore, 'host logs "cast peer=.. slot=primary ok=true" for the guest right click');
  check(last(guest).casts > guestCastsBefore, 'guest casts= counter grows');
  check(last(guest).hits > guestHitsBefore, 'guest hits= counter grows (damage numbers reach the guest)');

  // (a) Name tags above the other player's hero, on both sides.
  await grab(host, '2b-hote-pseudo-couleur');
  await grab(guest, '2b-invite-pseudo-couleur');

  fs.rmSync(tmp, { force: true });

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
  clearInterval(sampler);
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
