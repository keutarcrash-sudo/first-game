// Tests du serveur de mise en relation (vrais sockets sur un port libre).
const test = require("node:test");
const assert = require("node:assert/strict");
const WebSocket = require("ws");
const { createServer } = require("./server.js");

const ALPHABET = "ABCDEFGHJKMNPQRSTUVWXYZ23456789";

/** Client de test : file d'attente de messages JSON reçus. */
function connect(port) {
  return new Promise((resolve, reject) => {
    const ws = new WebSocket(`ws://127.0.0.1:${port}`);
    const queue = [];
    const waiters = [];
    ws.on("message", (raw) => {
      const msg = JSON.parse(raw.toString());
      const w = waiters.shift();
      if (w) w(msg); else queue.push(msg);
    });
    const client = {
      ws,
      send: (obj) => ws.send(typeof obj === "string" ? obj : JSON.stringify(obj)),
      next: (ms = 1000) => new Promise((res, rej) => {
        if (queue.length) return res(queue.shift());
        const t = setTimeout(() => rej(new Error("timeout: aucun message")), ms);
        waiters.push((m) => { clearTimeout(t); res(m); });
      }),
      /** Vrai si aucun message n'arrive pendant ms. */
      silent: async (ms = 150) => {
        if (queue.length) return false;
        await new Promise((r) => setTimeout(r, ms));
        return queue.length === 0;
      },
      closed: () => new Promise((res) => ws.readyState === WebSocket.CLOSED ? res() : ws.once("close", res)),
      close: () => { ws.close(); return client.closed(); },
    };
    ws.once("open", () => resolve(client));
    ws.once("error", reject);
  });
}

async function withServer(fn, opts = {}) {
  const server = await createServer({ port: 0, ...opts });
  const clients = [];
  const open = async () => { const c = await connect(server.port); clients.push(c); return c; };
  try {
    await fn(server, open);
  } finally {
    for (const c of clients) c.ws.terminate();
    await server.close();
  }
}

async function makeRoom(open) {
  const host = await open();
  host.send({ type: "create" });
  const created = await host.next();
  return { host, created };
}

test("create : code de 4 caracteres de l'alphabet et id 1", () => withServer(async (_s, open) => {
  const { created } = await makeRoom(open);
  assert.equal(created.type, "created");
  assert.equal(created.id, 1);
  assert.equal(created.code.length, 4);
  for (const ch of created.code) assert.ok(ALPHABET.includes(ch), ch);
}));

test("join : joined id 2, l'hote recoit peer_joined id 2", () => withServer(async (_s, open) => {
  const { host, created } = await makeRoom(open);
  const guest = await open();
  guest.send({ type: "join", code: created.code });
  assert.deepEqual(await guest.next(), { type: "joined", code: created.code, id: 2 });
  assert.deepEqual(await host.next(), { type: "peer_joined", id: 2 });
}));

test("join : code en minuscules et avec espaces accepte", () => withServer(async (_s, open) => {
  const { created } = await makeRoom(open);
  const guest = await open();
  guest.send({ type: "join", code: ` ${created.code.toLowerCase()} ` });
  const msg = await guest.next();
  assert.equal(msg.type, "joined");
  assert.equal(msg.code, created.code);
}));

test("join : code inconnu -> not_found", () => withServer(async (_s, open) => {
  const guest = await open();
  guest.send({ type: "join", code: "ZZZZ" });
  assert.deepEqual(await guest.next(), { type: "error", reason: "not_found" });
}));

test("4e connexion -> full (maxPlayers 3)", () => withServer(async (_s, open) => {
  const { created } = await makeRoom(open);
  for (let i = 0; i < 2; i++) {
    const g = await open();
    g.send({ type: "join", code: created.code });
    assert.equal((await g.next()).type, "joined");
  }
  const fourth = await open();
  fourth.send({ type: "join", code: created.code });
  assert.deepEqual(await fourth.next(), { type: "error", reason: "full" });
}));

test("apres lock -> started", () => withServer(async (_s, open) => {
  const { host, created } = await makeRoom(open);
  host.send({ type: "lock" });
  const guest = await open();
  guest.send({ type: "join", code: created.code });
  assert.deepEqual(await guest.next(), { type: "error", reason: "started" });
}));

test("lock par un invite est ignore", () => withServer(async (_s, open) => {
  const { created } = await makeRoom(open);
  const g1 = await open();
  g1.send({ type: "join", code: created.code });
  await g1.next();
  g1.send({ type: "lock" });
  const g2 = await open();
  g2.send({ type: "join", code: created.code });
  assert.equal((await g2.next()).type, "joined");
}));

test("signal de 2 vers 1 : from 2 et data intact", () => withServer(async (_s, open) => {
  const { host, created } = await makeRoom(open);
  const guest = await open();
  guest.send({ type: "join", code: created.code });
  await guest.next();
  await host.next(); // peer_joined
  const data = { kind: "candidate", media: "0", index: 0, name: "candidate:1 1 UDP 2 1.2.3.4 5 typ host" };
  guest.send({ type: "signal", to: 1, data });
  assert.deepEqual(await host.next(), { type: "signal", from: 2, data });
  host.send({ type: "signal", to: 2, data: { kind: "offer", sdp: "v=0" } });
  assert.deepEqual(await guest.next(), { type: "signal", from: 1, data: { kind: "offer", sdp: "v=0" } });
}));

test("signal vers un id absent : ignore sans fermer", () => withServer(async (_s, open) => {
  const { host } = await makeRoom(open);
  host.send({ type: "signal", to: 99, data: { kind: "offer", sdp: "x" } });
  assert.ok(await host.silent());
  assert.equal(host.ws.readyState, WebSocket.OPEN);
}));

test("l'invite part -> l'hote recoit peer_left", () => withServer(async (_s, open) => {
  const { host, created } = await makeRoom(open);
  const guest = await open();
  guest.send({ type: "join", code: created.code });
  await guest.next();
  await host.next();
  await guest.close();
  assert.deepEqual(await host.next(), { type: "peer_left", id: 2 });
}));

test("l'hote part -> host_left, puis code not_found", () => withServer(async (_s, open) => {
  const { host, created } = await makeRoom(open);
  const guest = await open();
  guest.send({ type: "join", code: created.code });
  await guest.next();
  await host.next();
  await host.close();
  assert.deepEqual(await guest.next(), { type: "host_left" });
  const late = await open();
  late.send({ type: "join", code: created.code });
  assert.deepEqual(await late.next(), { type: "error", reason: "not_found" });
}));

test("JSON invalide ou type inconnu -> bad_request", () => withServer(async (_s, open) => {
  const c = await open();
  c.send("pas du json {");
  assert.deepEqual(await c.next(), { type: "error", reason: "bad_request" });
  c.send({ type: "nimportequoi" });
  assert.deepEqual(await c.next(), { type: "error", reason: "bad_request" });
  c.send({ type: "join" });
  assert.deepEqual(await c.next(), { type: "error", reason: "bad_request" });
}));

test("deux salles ne se melangent jamais", () => withServer(async (_s, open) => {
  const a = await makeRoom(open);
  const b = await makeRoom(open);
  assert.notEqual(a.created.code, b.created.code);
  const ga = await open();
  ga.send({ type: "join", code: a.created.code });
  await ga.next();
  await a.host.next();
  ga.send({ type: "signal", to: 1, data: { kind: "offer", sdp: "A" } });
  assert.equal((await a.host.next()).data.sdp, "A");
  assert.ok(await b.host.silent());
}));

test("ids jamais reutilises : 2 part, le suivant recoit 3", () => withServer(async (_s, open) => {
  const { host, created } = await makeRoom(open);
  const g2 = await open();
  g2.send({ type: "join", code: created.code });
  await g2.next();
  await host.next();
  await g2.close();
  await host.next(); // peer_left
  const g3 = await open();
  g3.send({ type: "join", code: created.code });
  assert.deepEqual(await g3.next(), { type: "joined", code: created.code, id: 3 });
}));

test("collision de code : nouveau tirage", () => {
  // rng fige : 1er salon = AAAA ; le 2e tire d'abord AAAA (collision) puis BBBB.
  const seq = [0, 0, 0, 0, 0, 0, 0, 0, 1 / 31, 1 / 31, 1 / 31, 1 / 31];
  let i = 0;
  const rng = () => (i < seq.length ? seq[i++] : 2 / 31);
  return withServer(async (_s, open) => {
    const a = await makeRoom(open);
    const b = await makeRoom(open);
    assert.equal(a.created.code, "AAAA");
    assert.equal(b.created.code, "BBBB");
  }, { rng });
});

test("message trop gros -> connexion fermee", () => withServer(async (_s, open) => {
  const c = await open();
  const closed = c.closed();
  c.send("x".repeat(70 * 1024));
  await closed;
  assert.equal(c.ws.readyState, WebSocket.CLOSED);
}));

test("tous les codes pris -> error busy, sans boucler", () => withServer(async (_s, open) => {
  const a = await makeRoom(open); // rng fige : toujours AAAA
  assert.equal(a.created.code, "AAAA");
  const b = await open();
  b.send({ type: "create" });
  assert.deepEqual(await b.next(), { type: "error", reason: "busy" });
}, { rng: () => 0 }));
