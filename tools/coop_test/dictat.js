// Real "Dictat pur and what both modes share" scenario (coop 4a): countdown, guest world map, shop « Pour qui ? »,
// build grid, then a second game without countdown where both click « Prêt ». Debug export (F7 = enter a shop).
// Env: BASE_URL (served web export), EVIDENCE (retained screenshots folder).
// Exit codes: 0 DICTAT OK, 1 DICTAT FAIL, 3 no shop next to the start of this random map (rerun).
const { chromium } = require('playwright');
const path = require('path');
const fs = require('fs');

const BASE_URL = process.env.BASE_URL || 'http://localhost:8080/index.html';
const EVIDENCE = process.env.EVIDENCE || path.join(__dirname, '..', '..', 'production', 'qa', 'evidence');
fs.mkdirSync(EVIDENCE, { recursive: true });
const VIEW = { width: 1280, height: 900 };
const DEBUG_DIR = process.env.DEBUG_DIR || path.join(require('os').tmpdir(), 'coop-dictat-debug');
fs.mkdirSync(DEBUG_DIR, { recursive: true });

// Click coordinates (CSS px), 2-player lobby.
const START_COOP = [639, 544];
const CHOICE_CREATE = [639, 394];
const CHOICE_CODE = [524, 458];
const CHOICE_JOIN = [716, 458];
const HOST = { hero: [535, 339], ready: [640, 403], launch: [640, 694] };
const GUEST = { hero: [535, 375], ready: [640, 439] };
const MAP_GO = [1090, 830]; // "C'EST PARTI !" on the world map
// Lobby name fields (distinct names make the captures readable) and
const NAMES = { hote: ['Alice', [715, 262]], invite: ['Bruno', [715, 298]] };
const COUNTDOWN_BOX = [640, 621]; // host's « Compte à rebours » check box in the lobby (checked by default)
// Card screen (first card of the offer), measured on the 1280x900 viewport.
const CARD0 = [331, 446];
// Shop: the item cards of the stall (tried left to right until one opens « Pour qui ? »), the guest's
// button and « Annuler » in that choice, « Partir ».
const SHOP_ITEMS = [[228, 470], [500, 470], [773, 470], [1045, 470]];
const PICK_GUEST = [768, 474];
const PICK_CANCEL = [640, 566];
const SHOP_LEAVE = [823, 727]; // lower once « Pseudo reçoit Objet » is written above the stall
// « Prêt » (bottom right, above « C'est parti ! »).
const READY = [1194, 766];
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
// EVIDENCE as coop-etape4a-<name>.png; `dir` overrides it for the debug ones.
async function grab(page, name, dir = EVIDENCE) {
  await page.evaluate(() => { window.__grabbed = null; window.__want = true; });
  for (let i = 0; i < 200; i++) {
    const d = await page.evaluate(() => window.__grabbed);
    if (d) {
      fs.writeFileSync(path.join(dir, dir === EVIDENCE ? `coop-etape4a-${name}.png` : `${name}.png`), Buffer.from(d.split(',')[1], 'base64'));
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

// A failed step ends the scenario: « DICTAT FAIL: <step> », both screens saved in DEBUG_DIR.
class StepFailed extends Error {}
let pages = [];
async function must(ok, label) {
  console.log((ok ? 'PASS ' : 'FAIL ') + label);
  if (ok) return;
  for (const p of pages) await grab(p, `echec-${p.name}`, DEBUG_DIR).catch(() => {});
  throw new StepFailed(label);
}

// Two pages, lobby, launch: the game is on the opening world map. countdown=false unchecks the host's box.
async function start(browser, countdown) {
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
  await click(host, HOST.hero); await click(guest, GUEST.hero);
  await sleep(1000);
  await grab(host, 'lobby', DEBUG_DIR);
  if (!countdown) {
    await click(host, COUNTDOWN_BOX);
    await sleep(1000);
    await grab(host, 'lobby-sans-compte-a-rebours', DEBUG_DIR);
  }
  await click(host, HOST.ready); await click(guest, GUEST.ready);
  await must(await waitLog(host, /state players=2 mode=dictat ready=2/, 10000), 'both players ready, mode Dictat pur');
  await click(host, HOST.launch);
  await must(await waitLog(host, /view=launched/, 20000) && await waitLog(guest, /view=launched/, 20000), 'both see view=launched');
  await must(await waitPhase(host, 4, 30000) && await waitPhase(guest, 4, 30000), 'both start on the world map phase');
  await sleep(1500);
  return { host, guest };
}
const close = async () => { for (const p of pages) await p.context().close(); pages = []; };

async function countdownGame(browser) {
  const { host, guest } = await start(browser, true);
  await click(host, MAP_GO);
  await must(await waitPhase(host, 1, 30000) && await waitPhase(guest, 1, 30000), 'both reach the build phase');
  await sleep(2000);
  await host.keyboard.press('Space');
  await must(await waitPhase(host, 0, 15000) && await waitPhase(guest, 0, 15000), 'wave 1: both in combat');
  await must(await waitPhase(host, 2, 240000) && await waitPhase(guest, 2, 30000), 'wave 1 won: both on the card choice');
  await sleep(5000); // offers are shown after the « +N cristaux » banner
  const maps = count(guest, /map_shown choosing=true/);
  const countdowns = count(host, /countdown kind=map/);
  // With software rendering the offer can show late: click again as long as the card phase lasts.
  for (let i = 0; i < 4 && last(host).phase === 2; i++) {
    await click(host, CARD0);
    await sleep(1000);
    await click(guest, CARD0);
    await waitPhase(host, 4, 8000);
  }
  await must(await waitPhase(host, 4, 30000) && await waitPhase(guest, 4, 30000), 'both on the world map after the cards');

  // ---- The choosing map: countdown on both screens, the guest sees the map ---------------------------
  await must(await waitLogs(host, /countdown kind=map left=45/, countdowns + 1, 10000), 'host logs "countdown kind=map left=45"');
  await must(await waitLogs(guest, /map_shown choosing=true/, maps + 1, 10000), 'guest logs "map_shown choosing=true"');
  const got = count(guest, /got countdown=/);
  await must(await waitLogs(guest, /got countdown=/, got + 2, 10000), 'guest logs "got countdown=" on the map');
  await sleep(1000);
  await grabBoth(host, 'hote-carte-compte-a-rebours', guest, 'invite-carte-compte-a-rebours');
  // A shop next to the start is needed for F7: the map is drawn anew in every game.
  const shops = await findNodes(host, 'house');
  if (!shops.length) {
    console.log('NO SHOP NEXT TO THE START: rerun the scenario');
    await browser.close();
    process.exit(3);
  }
  await host.mouse.move(shops[0][0], shops[0][1]);
  await sleep(2500);
  await grabBoth(host, 'hote-survole-un-lieu', guest, 'invite-lieu-entoure');

  // ---- F7: the shop, an item for the guest -----------------------------------------------------------
  await host.keyboard.press('F7');
  await must(await waitPhase(host, 5, 15000) && await waitPhase(guest, 5, 15000), 'F7: both in the shop place');
  await must(await waitLog(host, /countdown kind=place left=45/, 10000), 'host logs "countdown kind=place left=45"');
  await sleep(2000);
  await grab(host, 'hote-magasin');
  let given = false;
  for (const card of SHOP_ITEMS) {
    await click(host, card);
    await sleep(1500);
    await grab(host, 'hote-magasin-pour-qui');
    await click(host, PICK_GUEST);
    if (await waitLogFast(host, /shop_give peer=(?!1 )\d+ item=\S+/, 3000)) { given = true; break; }
    await grab(host, `magasin-clic-${card[0]}`, DEBUG_DIR);
    await click(host, PICK_CANCEL);
    await sleep(700);
  }
  await must(given, 'host logs "shop_give peer=<guest> item=…" (an affordable item given to the guest)');
  console.log(host.logs.find((l) => /shop_give/.test(l)));
  await sleep(300);
  await grabBoth(host, 'hote-magasin-apres-don', guest, 'invite-recoit-objet');

  // ---- The host leaves: build phase with the grid; nobody touches anything until zero -----------------
  const expired = count(host, /countdown_expired kind=build/);
  const builds = count(host, /countdown kind=build left=45/);
  await click(host, SHOP_LEAVE);
  await must(await waitPhase(host, 1, 15000) && await waitPhase(guest, 1, 15000), 'both in the build phase after the shop');
  await must(await waitLogs(host, /countdown kind=build left=45/, builds + 1, 10000), 'host logs "countdown kind=build left=45"');
  await sleep(3000);
  await grabBoth(host, 'hote-quadrillage', guest, 'invite-quadrillage');
  await must(await waitLogs(host, /countdown_expired kind=build/, expired + 1, 90000), 'host logs "countdown_expired kind=build"');
  await must(await waitPhase(host, 0, 15000) && await waitPhase(guest, 0, 15000), 'wave 2 starts by itself');
  await must(last(host).wave === 2 && last(guest).wave === 2, 'it is wave 2 on both screens');
  await close();
}

async function readyGame(browser) {
  const { host, guest } = await start(browser, false);
  await grabBoth(host, 'hote-pret-carte', guest, 'invite-pret-carte');
  await click(host, MAP_GO);
  await must(await waitPhase(host, 1, 30000) && await waitPhase(guest, 1, 30000), 'no countdown: both reach the build phase');
  await sleep(3000);
  await must(!count(host, /countdown kind=/) && !count(guest, /got countdown=/), 'no countdown line on either side');
  await click(guest, READY);
  await sleep(2500);
  await grabBoth(host, 'hote-pret-1-sur-2', guest, 'invite-pret-1-sur-2');
  await must(last(host).phase === 1 && last(guest).phase === 1, 'one « Prêt » out of two: still building');
  // « Prêts : 2/2 » itself cannot be captured: the host sends it and the « nothing awaited » count of the next
  // screen in the same frame, so neither side ever draws it (the retained captures show 1/2).
  await click(host, READY);
  await must(await waitLog(host, /all_ready kind=build/, 10000), 'host logs "all_ready kind=build"');
  await must(await waitPhase(host, 0, 15000) && await waitPhase(guest, 0, 15000), 'both « Prêt »: the wave starts');
  await close();
}

(async () => {
  const browser = await chromium.launch({ args: ['--use-gl=swiftshader', '--enable-unsafe-swiftshader'] });
  try {
    await countdownGame(browser);
    await readyGame(browser);
  } catch (e) {
    if (!(e instanceof StepFailed)) throw e;
    console.log(`DICTAT FAIL: ${e.message}`);
    await browser.close();
    process.exit(1);
  }
  await browser.close();
  console.log('DICTAT OK');
  process.exit(0);
})().catch((e) => { console.error(e); process.exit(2); });
