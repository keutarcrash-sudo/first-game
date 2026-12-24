// Real "Démocrachie" scenario (coop 4b), host + 1 guest, countdown on: wave 1 (nobody plans), the guest and the
// host vote for two different places (tie drawn by the host, same result on both sides), then BUILD where each
// plans one Canon at his own spot (one bought, placed midway), wave 2 (ended by F4), then BUILD where both own « Canon 1 » (reserve
// bar, then upgrade panel in plan mode on its ghost). Debug export, like dictat.
// Env: BASE_URL (served web export), EVIDENCE (retained screenshots folder).
// Exit codes: 0 DEMOCRACHIE OK, 1 DEMOCRACHIE FAIL, 3 only one place next to the start of this random map (rerun).
const { chromium } = require('playwright');
const path = require('path');
const fs = require('fs');

const BASE_URL = process.env.BASE_URL || 'http://localhost:8080/index.html';
const EVIDENCE = process.env.EVIDENCE || path.join(__dirname, '..', '..', 'production', 'qa', 'evidence');
fs.mkdirSync(EVIDENCE, { recursive: true });
const VIEW = { width: 1280, height: 900 };
const DEBUG_DIR = process.env.DEBUG_DIR || path.join(require('os').tmpdir(), 'coop-democrachie-debug');
fs.mkdirSync(DEBUG_DIR, { recursive: true });

// Click coordinates (CSS px), 2-player lobby.
const START_COOP = [639, 544];
const CHOICE_CREATE = [639, 394];
const CHOICE_CODE = [524, 458];
const CHOICE_JOIN = [716, 458];
const HOST = { hero: [535, 339], ready: [640, 403], launch: [640, 694] };
const GUEST = { hero: [535, 375], ready: [640, 439] };
const NAMES = { hote: ['Alice', [715, 262]], invite: ['Bruno', [715, 298]] };
const MODE = [623, 561]; // host's mode selector in the lobby (2 players)
const MODE_DEMOCRACY = [501, 625];
const MAP_GO = [1090, 830]; // "C'EST PARTI !" on the world map
const CARD0 = [331, 446];
// BUILD screen (arena seen whole): the two players' spots and the point midway between them.
const HOST_SPOT = [520, 330];
const GUEST_SPOT = [640, 490];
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
  page.logs = [];
  page.ticks = [];
  page.on('console', (m) => {
    const t = m.text();
    if (!t.includes('[coop]')) return;
    if (/\[coop\] got (hit|fx)/.test(t)) return;
    page.logs.push(t);
    const k = /tick heroes=(\d+) enemies=(\d+) coins=(\d+) towers=(\d+) phase=(\d+) wave=(\d+).* gold=(\d+)$/.exec(t);
    if (k) page.ticks.push({ t: Date.now(), enemies: +k[2], phase: +k[5], wave: +k[6], gold: +k[7] });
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

// Saves the canvas as read at the game's next frame (full resolution: scale 2). Retained captures go to
// EVIDENCE as coop-etape4b-<name>.png; `dir` overrides it for the debug ones.
async function grab(page, name, dir = EVIDENCE) {
  await page.evaluate(() => { window.__grabbed = null; window.__want = true; });
  for (let i = 0; i < 200; i++) {
    const d = await page.evaluate(() => window.__grabbed);
    if (d) {
      fs.writeFileSync(path.join(dir, dir === EVIDENCE ? `coop-etape4b-${name}.png` : `${name}.png`), Buffer.from(d.split(',')[1], 'base64'));
      return true;
    }
    await sleep(30);
  }
  console.log('grab failed for', name);
  return false;
}
// Finds the nodes of the given kind (chest | moon | house) in the column at CSS x `cx` (default: the first one) of the world map (drawn anew each game).
async function findNodes(page, kind, cx = 249) {
  const f = path.join(require('os').tmpdir(), `coop-map-${process.pid}.png`);
  await page.evaluate(() => { window.__grabbed = null; window.__want = true; });
  for (let i = 0; i < 100; i++) {
    const d = await page.evaluate(() => window.__grabbed);
    if (d) { fs.writeFileSync(f, Buffer.from(d.split(',')[1], 'base64')); break; }
    await sleep(30);
  }
  const out = require('child_process').execFileSync('python3', ['-I', path.join(__dirname, 'find_node.py'), f, kind, String(cx)]).toString().trim();
  fs.rmSync(f, { force: true });
  return out ? out.split('\n').map((l) => l.split(' ').map(Number)) : [];
}
const waitLogs = (page, re, n, timeout) => waitUntil(() => page.logs.filter((l) => re.test(l)).length >= n, timeout);
const last = (p) => p.ticks[p.ticks.length - 1];
const waitPhase = (p, ph, timeout) => waitUntil(() => p.ticks.length && last(p).phase === ph, timeout);
const waitLog = (page, re, timeout) => waitLogs(page, re, 1, timeout);
const waitLogFast = (page, re, timeout) => waitUntilFast(() => page.logs.some((l) => re.test(l)), timeout);
const grabBoth = (a, an, b, bn) => Promise.all([grab(a, an), grab(b, bn)]);
const count = (page, re) => page.logs.filter((l) => re.test(l)).length;

// A failed step ends the scenario: « DEMOCRACHIE FAIL: <step> », both screens saved in DEBUG_DIR.
class StepFailed extends Error {}
let pages = [];
async function must(ok, label) {
  console.log((ok ? 'PASS ' : 'FAIL ') + label);
  if (ok) return;
  for (const p of pages) await grab(p, `echec-${p.name}`, DEBUG_DIR).catch(() => {});
  throw new StepFailed(label);
}

// Two pages, lobby in Démocrachie, launch: the game is on the opening world map.
async function start(browser) {
  const host = await open(browser, 'hote');
  const guest = await open(browser, 'invite');
  pages = [host, guest];
  await sleep(15000);
  for (const p of pages) await click(p, START_COOP);
  await waitLog(host, /view=choice/);
  await click(host, CHOICE_CREATE);
  await must(await waitLog(host, /view=lobby code=\w{4} players=1/), 'host creates a game');
  const code = /code=(\w{4})/.exec(host.logs.find((l) => /view=lobby/.test(l)))[1];
  await click(guest, CHOICE_CODE);
  await guest.keyboard.type(code);
  await click(guest, CHOICE_JOIN);
  await must(await waitLog(guest, /view=lobby/), 'guest joins the room');
  await sleep(3000);
  for (const p of pages) {
    const [name, field] = NAMES[p.name];
    await click(p, field);
    await p.keyboard.press('Control+A');
    await p.keyboard.type(name);
    await p.keyboard.press('Enter');
    await sleep(500);
  }
  await click(host, MODE);
  await sleep(1500);
  await click(host, MODE_DEMOCRACY);
  await must(await waitLog(host, /state players=2 mode=democrachie/, 10000), 'the lobby is in Démocrachie');
  await click(host, HOST.hero); await click(guest, GUEST.hero);
  await sleep(1000);
  await click(host, HOST.ready); await click(guest, GUEST.ready);
  // A click is sometimes lost with software rendering: « Prêt » is a toggle, so the guest clicks again only if unheard.
  if (!await waitLog(host, /state players=2 mode=democrachie ready=2/, 10000)) await click(guest, GUEST.ready);
  await must(await waitLog(host, /state players=2 mode=democrachie ready=2/, 10000), 'both players ready');
  await click(host, HOST.launch);
  await must(await waitLog(host, /view=launched/, 20000) && await waitLog(guest, /view=launched/, 20000), 'both see view=launched');
  await must(await waitPhase(host, 4, 30000) && await waitPhase(guest, 4, 30000), 'both start on the world map phase');
  await sleep(1500);
  return { host, guest };
}

const both = async (fn) => (await fn(pages[0])) && fn(pages[1]);
const phaseBoth = (ph, timeout) => both((p) => waitPhase(p, ph, timeout));
// Latest value of a « plan peer=N ... at=Label:x,y;... » line, as {label: [x, y]}.
function planSpots(host, peerRe) {
  const line = host.logs.filter((l) => peerRe.test(l)).pop() || '';
  const at = line.split(' at=')[1] || '';
  return Object.fromEntries(at.split(';').filter(Boolean).map((s) => {
    const [label, xy] = s.split(':');
    return [label, xy.split(',').map(Number)];
  }));
}
function placedAt(host, label) {
  const line = host.logs.filter((l) => l.includes(`tower_placed label=${label} at=`)).pop();
  return line ? line.split(' at=')[1].split(',').map(Number) : null;
}
const midway = (a, b, c) => a && b && c && Math.abs(c[0] - (a[0] + b[0]) / 2) <= 2 && Math.abs(c[1] - (a[1] + b[1]) / 2) <= 2;

// Wave won: each takes a card, both reach the world map. `skip`: the debug shortcut F4 ends it (idle heroes
// can lose a later wave on an unlucky map).
async function winWave(host, guest, wave, skip = false) {
  await must(await phaseBoth(0, 20000), `wave ${wave}: both in combat`);
  if (skip) {
    await sleep(3000);
    await host.keyboard.press('F4');
  }
  await must(await waitPhase(host, 2, 300000) && await waitPhase(guest, 2, 30000), `wave ${wave} won: both on the card choice`);
  await sleep(5000); // offers are shown after the « +N cristaux » banner
  // With software rendering the offer can show late: click again as long as the card phase lasts.
  for (let i = 0; i < 4 && last(host).phase === 2; i++) {
    await click(host, CARD0);
    await sleep(1000);
    await click(guest, CARD0);
    await waitPhase(host, 4, 8000);
  }
  await must(await phaseBoth(4, 90000), `both on the world map after the cards of wave ${wave}`);
}

// The place ends by itself (countdown 45 s, or the treasure's 60 s), then both are in BUILD.
async function passPlace(host, guest) {
  await must(await phaseBoth(1, 150000), 'the place ends, both reach the build phase');
}

async function scenario(browser) {
  const { host, guest } = await start(browser);
  await click(host, MAP_GO);
  await must(await phaseBoth(1, 30000), 'both reach the first build phase');
  await must(await waitLog(guest, /got plan_open seq=\d+ towers=0 gold=100/, 10000), 'guest gets plan_open (no tower, pot 100)');
  // Wave 1: nobody plans, the countdown starts it.
  await must(await waitLog(host, /countdown_expired kind=build/, 90000), 'countdown of the first build phase expires');
  await must(await waitLog(host, /plan_resolved bought=0 placed=0/, 10000), 'nothing planned: nothing bought');
  const maps = count(guest, /map_shown choosing=true/);
  await winWave(host, guest, 1);

  // ---- The voted map: two different places, tie drawn by the host ------------------------------------
  await must(await waitLogs(guest, /map_shown choosing=true/, maps + 1, 20000), 'guest sees the choosing map');
  await sleep(1500);
  let nodes = [];
  for (const kind of ['chest', 'moon', 'house']) nodes = nodes.concat(await findNodes(host, kind));
  nodes.sort((a, b) => a[1] - b[1]);
  if (nodes.length < 2) {
    console.log('ONLY ONE PLACE NEXT TO THE START: rerun the scenario');
    await browser.close();
    process.exit(3);
  }
  await click(host, nodes[0]);
  await must(await waitLog(host, /vote peer=1 kind=map option=/, 10000), 'host votes on the map');
  await click(guest, nodes[1]);
  await must(await waitLog(host, /vote peer=(?!1 )\d+ kind=map option=/, 10000), 'guest votes on the map');
  const options = [/vote peer=1 kind=map option=(\S+)/, /vote peer=(?!1 )\d+ kind=map option=(\S+)/]
    .map((re) => re.exec(host.logs.find((l) => re.test(l)))[1]);
  await must(options[0] !== options[1], `the two votes differ (${options.join(' / ')})`);
  await sleep(1500);
  await grabBoth(host, 'hote-carte-votes', guest, 'invite-carte-votes');
  await must(await waitLog(host, /vote_resolved kind=map result=\S+ tie=true/, 90000), 'host logs "vote_resolved kind=map ... tie=true"');
  const result = /result=(\S+)/.exec(host.logs.find((l) => /vote_resolved kind=map/.test(l)))[1];
  await must(options.includes(result), `the drawn place ${result} is one of the two voted`);
  await must(await waitLog(guest, new RegExp(`got vote_resolved kind=map result=${result} tie=true`), 10000), 'guest gets the same result');
  await must(await phaseBoth(5, 15000), 'both in the drawn place');
  await sleep(1500);
  await grabBoth(host, 'hote-lieu-tire', guest, 'invite-lieu-tire');
  await passPlace(host, guest);
  await sleep(2500);
  const built = count(host, /plan_resolved bought=/);

  // ---- Build: each plans one Canon at his own spot ----------------------------------------------------
  await click(host, HOST_SPOT);
  await must(await waitLog(host, /plan peer=1 buys=1 spots=1/, 10000), 'host plans one Canon');
  await click(guest, GUEST_SPOT);
  await must(await waitLog(host, /plan peer=(?!1 )\d+ buys=1 spots=1/, 10000), 'guest plans one Canon');
  const p = planSpots(host, /plan peer=1 /)['Canon 1'];
  const q = planSpots(host, /plan peer=(?!1 )\d+ /)['Canon 1'];
  await must(p && q && Math.hypot(p[0] - q[0], p[1] - q[1]) > 200, 'both call it « Canon 1 », at two distant spots');
  await host.mouse.move(100, 700); await guest.mouse.move(100, 700); // no preview on the captures
  await sleep(1500);
  await grabBoth(host, 'hote-plan', guest, 'invite-plan');
  await must(await waitLogs(host, /plan_resolved bought=/, built + 1, 90000), 'host resolves the plans at zero');
  await must(/bought=1 placed=1/.test(host.logs.filter((l) => /plan_resolved bought=/.test(l)).pop()), 'one Canon bought and placed (2 votes of 2)');
  const c = placedAt(host, 'Canon 1');
  await must(midway(p, q, c), `Canon 1 placed midway: ${p} + ${q} -> ${c}`);
  await must(await waitLog(guest, /got plan_resolved/, 10000), 'guest gets the resolution');
  await sleep(1000);
  await grabBoth(host, 'hote-resultat', guest, 'invite-resultat');
  await must(await phaseBoth(0, 20000), 'wave 2 starts');
  await winWave(host, guest, 2, true);

  // ---- Third build phase: the owned Canon waits in the reserve -----------------------------------------
  await sleep(1500);
  await must(await phaseBoth(5, 90000), 'nobody votes: a place is drawn at zero');
  await passPlace(host, guest);
  await must(await waitLog(guest, /got plan_open seq=\d+ towers=1 /, 10000), 'guest gets plan_open with one owned tower');
  await sleep(2500);
  const resolved = count(host, /plan_resolved bought=/);
  await grabBoth(host, 'hote-reserve', guest, 'invite-reserve');
  // The owned Canon is selected: a click places it, a click on it opens the panel.
  for (const page of pages) { await click(page, HOST_SPOT); await sleep(800); }
  await must(await waitLog(host, /plan peer=1 buys=0 spots=1 at=Canon 1:/, 10000), 'host places his owned « Canon 1 »');
  await click(guest, HOST_SPOT);
  await click(host, HOST_SPOT);
  await sleep(2000);
  await grabBoth(host, 'hote-panneau', guest, 'invite-panneau');
  await must(await waitLogs(host, /plan_resolved bought=/, resolved + 1, 90000), 'host resolves the second plans');
  await must(count(host, /tower_placed label=Canon 1 at=/) === 2, 'the owned Canon 1 is placed again');
  await sleep(1000);
  await grabBoth(host, 'hote-resultat-2', guest, 'invite-resultat-2');
  for (const page of pages) await page.context().close();
  pages = [];
}

(async () => {
  const browser = await chromium.launch({ args: ['--use-gl=swiftshader', '--enable-unsafe-swiftshader'] });
  try {
    await scenario(browser);
  } catch (e) {
    if (!(e instanceof StepFailed)) throw e;
    console.log(`DEMOCRACHIE FAIL: ${e.message}`);
    await browser.close();
    process.exit(1);
  }
  await browser.close();
  console.log('DEMOCRACHIE OK');
  process.exit(0);
})().catch((e) => { console.error(e); process.exit(2); });
