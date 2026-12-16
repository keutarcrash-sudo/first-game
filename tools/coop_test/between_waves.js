// Real "between waves" scenario (coop step 3): pot, card round per player, respawn cost, guest crystals.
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
// Card screen (3 cards in a row, reroll button under them), measured on the 1280x900 viewport.
const CARD = [[331, 446], [640, 446], [948, 446]];
const REROLL = [640, 677];
const END_TREE = [505, 582]; // « Arbre » on the end screen
const TREE_BACK = [1148, 856]; // « Retour » of the skill web screen
const TREASURE = [[365, 485], [640, 485], [913, 485]]; // the three rewards of the treasure screen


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
// Saves the canvas as read at the game's next frame (full resolution: scale 2) as the retained capture `name`.
async function grab(page, name) {
  await page.evaluate(() => { window.__grabbed = null; window.__want = true; });
  const ok = await (async () => {
    for (let i = 0; i < 100; i++) {
      const d = await page.evaluate(() => window.__grabbed);
      if (d) { fs.writeFileSync(path.join(EVIDENCE, `coop-etape3-${name}.png`), Buffer.from(d.split(',')[1], 'base64')); return true; }
      await sleep(30);
    }
    return false;
  })();
  if (!ok) console.log('grab failed for', name);
  return ok;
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
  check(await waitPhase(host, 4, 30000) && await waitPhase(guest, 4, 30000), 'both start on the world map phase');
  await sleep(1500);
  await click(host, MAP_GO);
  check(await waitPhase(host, 1, 30000) && await waitPhase(guest, 1, 30000), 'both reach the build phase');
  await sleep(2500);
  // The pot: the gold line of the HUD reads CAGNOTTE on both screens.
  await grabBoth(host, 'hote-cagnotte', guest, 'invite-cagnotte');

  // ---- Wave 1, then the card round -------------------------------------------------------------------
  await host.keyboard.press('Space');
  check(await waitPhase(host, 0, 15000) && await waitPhase(guest, 0, 15000), 'both enter combat');
  // The guest's crystals arrive when the wave is won (wave_won): « +N cristaux » is on his screen for a few seconds.
  const crystalsSeen = waitLogFast(guest, /\[coop\] crystals \+\d+/, 240000);
  check(await crystalsSeen, 'guest logs "[coop] crystals +N" after wave 1');
  await sleep(250);
  await grab(guest, 'invite-cristaux');
  console.log(guest.logs.find((l) => /crystals \+/.test(l)));
  check(await waitPhase(host, 2, 30000) && await waitPhase(guest, 2, 30000), 'both reach the card choice phase');
  await sleep(5000); // offers are shown after the « +N cristaux » banner
  await grab(guest, 'invite-offre-cartes');
  await grab(host, 'hote-offre-cartes');

  // The host chooses first: he waits for the guest.
  await click(host, CARD[0]);
  await sleep(2500);
  await grab(host, 'hote-attente');
  check(last(host).phase === 2, 'host still in the card phase while the guest has not chosen');

  // The guest rerolls once: the pot falls by the same amount on both screens.
  await sleep(2500);
  const goldBefore = { h: last(host).gold, g: last(guest).gold };
  console.log('pot before the reroll', goldBefore);
  await click(guest, REROLL);
  check(await waitLog(host, /choice peer=2 kind=reroll ok=true/, 8000), 'host logs "choice peer=2 kind=reroll ok=true"');
  await waitUntil(() => last(host).gold < goldBefore.h && last(guest).gold === last(host).gold, 20000);
  const goldAfter = { h: last(host).gold, g: last(guest).gold };
  console.log('pot after the reroll', goldAfter);
  check(goldAfter.h < goldBefore.h, 'the pot falls after the reroll (host)');
  check(goldAfter.h === goldAfter.g, 'the pot is the same on both screens after the reroll');
  await grab(guest, 'invite-offre-relancee');

  await click(guest, CARD[1]);
  check(await waitLog(host, /choice peer=2 kind=card ok=true/, 8000), 'host logs "choice peer=2 kind=card ok=true"');
  await sleep(1500);
  await grab(guest, 'invite-attente-apres-choix');
  check(await waitUntil(() => last(host).phase !== 2 && last(guest).phase !== 2, 20000), 'both leave the card phase once everyone chose');
  console.log('phases after the cards: host', last(host).phase, 'guest', last(guest).phase);
  await grabBoth(host, 'hote-apres-cartes', guest, 'invite-apres-cartes');

  // ---- The map: the treasure node first ------------------------------------------------------------------
  check(await waitPhase(host, 4, 20000), 'host is on the world map after the cards');
  await sleep(1500);
  const chests = await findNodes(host, 'chest');
  await grab(host, 'hote-carte-du-monde');
  const hasChest = chests.length > 0;
  console.log('treasure node next to the start:', hasChest);
  let col = 249; // CSS x of the map column the next click is in
  if (hasChest) {
    await click(host, chests[0]);
    check(await waitPhase(host, 5, 15000) && await waitPhase(guest, 5, 15000), 'both in the treasure place');
    col += 130;
  } else console.log('no treasure node next to the start in this map');
  await sleep(4000);
  await grabBoth(host, 'hote-tresor', guest, 'invite-tresor');
  if (hasChest) {
    // Each player has his own offer of three: the host takes the first, then the guest.
    await click(host, TREASURE[0]);
    await sleep(2500);
    await grab(host, 'hote-tresor-attente');
    await click(guest, TREASURE[0]);
    check(await waitLog(host, /choice peer=2 kind=treasure_item ok=true/, 8000), 'host logs "choice peer=2 kind=treasure_item ok=true"');
    await sleep(1000);
  } else {
    // Every node is a place (treasure, shop, rest) and the map is drawn anew in each game: without a treasure
    // next to the start this game cannot show the treasure round, so the scenario stops (exit 3) and is rerun.
    console.log('NO TREASURE NODE NEXT TO THE START: rerun the scenario');
    await browser.close();
    process.exit(3);
  }
  check(await waitPhase(host, 1, 30000) && await waitPhase(guest, 1, 30000), 'both in the build phase for wave 2');
  await sleep(2000);
  await host.keyboard.press('Space');
  check(await waitPhase(host, 0, 15000) && await waitPhase(guest, 0, 15000), 'both enter combat for wave 2');
  // ---- The guest hero dies (release build: no debug shortcut), the pot pays the way back ----------------
  // F8 (mode test, debug export) on the host kills the guest hero: no enemy hurts a hero before wave 3.
  const potBeforeDeath = last(host).gold;
  await sleep(4000);
  await host.keyboard.press('F8');
  await sleep(300);
  const died = await waitLogFast(host, /respawn peer=2/, 20000);
  check(died, 'host logs "[coop] respawn peer=2 gold=.. crystal_hp=.."');
  if (died) {
    await sleep(150);
    await grabBoth(host, 'hote-retour-paye', guest, 'invite-retour-paye');
    console.log(host.logs.find((l) => /respawn peer=2/.test(l)), '(pot before the death', potBeforeDeath + ')');
    await sleep(6000);
    check(last(host).gold < potBeforeDeath && last(guest).gold === last(host).gold, 'the pot paid, the same on both screens');
  }
  // ---- The run ends: F9 (mode test) destroys the crystal on the host, the guest sees his end screen ------------
  await host.keyboard.press('F9');
    await sleep(5000); // the screen is there and its level bar has finished filling
  await grab(guest, 'invite-ecran-de-fin');
  await grab(host, 'hote-ecran-de-fin');
  await click(guest, END_TREE);
  await sleep(1500);
  await grab(guest, 'invite-ecran-de-fin-arbre');
  await click(guest, TREE_BACK);
  await sleep(1500);
  await grab(guest, 'invite-ecran-de-fin-retour');
  await browser.close();
  console.log(failures === 0 ? 'BETWEEN WAVES OK' : `BETWEEN WAVES FAIL (${failures})`);
  process.exit(failures === 0 ? 0 : 1);
})().catch((e) => { console.error(e); process.exit(2); });
